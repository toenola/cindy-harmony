import { ORCA_WORKER_START_TIMEOUT_MS } from './OrcaCollaboration';
import { OrcaWorkerDraft } from './OrcaWorkerCreation';
import { applyInputLanguage } from '../messages/InputLanguage';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { NewSessionCreationIntent, readNewSessionCreationIntent } from './NewSessionCreationIntent';
import { PersistedInput } from '../messages/PersistentInputOutbox';
import { ModelRoute } from '../model-routing/ModelRoutingModels';
import { NewSessionAttachmentAccess, NewSessionAttachments } from '../attachments/NewSessionAttachments';
import { pluginEngineKey } from '../plugin-engines/PluginEngines';
import { WorktreeTargetUnavailable, WorktreeUnavailableReason, worktreeCreateOptions } from './NewSessionWorktree';
/**
 * 新任务乐观创建管线。
 *
 * 页面同步写入预生成 sessionId / clientId 的任务行与首条气泡后立即跳进详情；
 * 建链、幂等创建、首条 enqueue 与 ACK 丢失探测都在本 Store 后台串行完成，
 * 不依赖 NewSessionPage 的生命周期。
 */
import { DlClient, DlError, DlInvokeOptions } from '../device-link/DlClient';
import { DlChannels, sessionTopic } from '../device-link/DlProtocol';
import { RemoteImageRef, RemoteSerializedAttachment } from '../attachments/AttachmentModels';
import { InputQueueStore, QueuedInputItem, parseQueuedInputItem } from '../messages/InputQueueStore';
import { MessageStore } from '../messages/MessageStore';
import { RemoteSession, parseSession, readStr, recordOrEmpty, safeErrorMessage } from './TaskModels';
import { liveActivityKey, SessionMetaPatch, TaskStore, unwrapInvokeResult } from './TaskStore';
import { beginSessionStart, cancelSessionStart, isInputHeldByHost, trackSessionStart } from './homeActions';

const CREATE_ATTEMPTS = 3;
const CREATE_RETRY_BASE_DELAY_MS = 800;
const ENQUEUE_PROBE_DELAYS_MS: number[] = [1500, 2500, 4000, 8000];
const TEMPORARY_TOPIC_TIMEOUT_MS = 2_500;
const TEMPORARY_TOPIC_RETRY_MS = 2_000;
const TEMPORARY_TOPIC_HANDOFF_GRACE_MS = 300;

function creationDelay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => setTimeout(resolve, ms));
}

export function isTransientNewSessionError(error: Object | undefined): boolean {
  let code = '';
  if (error instanceof DlError) {
    code = error.code;
  } else if (error !== null && typeof error === 'object' && !Array.isArray(error)) {
    const rawCode = (error as Record<string, Object>)['code'];
    if (typeof rawCode === 'string') code = rawCode;
  }
  const message = safeErrorMessage(error);
  const text = `${code} ${message}`;
  const permanent = ['REMOTE_DISABLED', 'CHANNEL_NOT_ALLOWED', 'DEVICE_UNRESPONSIVE'];
  for (let i = 0; i < permanent.length; i++) {
    if (text.indexOf(permanent[i]) >= 0) return false;
  }
  const transient = [
    'DbClient not ready',
    'NOT_CONNECTED',
    'LINK_NOT_OPEN',
    'BACKPRESSURE',
    'DEVICE_OFFLINE',
    'DEVICE_LINK_TIMEOUT',
    'INVOKE_TIMEOUT',
    'REQUEST_TIMEOUT',
    'NETWORK_UNAVAILABLE',
    'Network request failed',
  ];
  for (let i = 0; i < transient.length; i++) {
    if (text.indexOf(transient[i]) >= 0) return true;
  }
  const lower = text.toLowerCase();
  return lower.indexOf('backpressure') >= 0
    || lower.indexOf('timeout') >= 0
    || lower.indexOf('temporar') >= 0;
}

export function exactNewSessionRecord(
  value: Object | undefined,
  expectedSessionId: string,
): Record<string, Object> | undefined {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return undefined;
  }
  const record = value as Record<string, Object>;
  return readStr(record, 'id') === expectedSessionId ? record : undefined;
}

export function decideNewSessionRecoveryAction(intent: string, exactProbe: string): string {
  if (exactProbe === 'found') return 'resume';
  if (exactProbe === 'missing') return intent === 'edit' ? 'edit' : 'create';
  return 'hold';
}

export function shouldBlockNewSessionRemoteOperation(
  pendingLocalCreation: boolean,
  status: string,
): boolean {
  return pendingLocalCreation || status === 'running' || status === 'waiting-connection' || status === 'create-failed';
}

export class NewSessionCreationParams {
  attachments: NewSessionAttachments | null = null;
  intent: NewSessionCreationIntent | null = null;
  releaseAssets: (() => void) | undefined = undefined;
  cancelRuntime: (() => void) | undefined = undefined;
  prepareRuntime: ((current: () => boolean) => Promise<void>) | undefined = undefined;
  deviceId: string = '';
  session: RemoteSession = new RemoteSession();
  orcaEnable?: Record<string, Object>;
  createOptions: Record<string, Object> = {};
  firstMessageClientId: string = '';
  firstMessageText: string = '';
  firstMessageImages: RemoteImageRef[] = [];
  firstMessageFiles: RemoteSerializedAttachment[] = [];
  planModeArm: boolean = false;
  legacyPlanRestore: string = '';
  prepareWorktree: ((current: () => boolean) => Promise<string>) | undefined = undefined;
  finishWorktree: ((claimed: boolean) => Promise<void>) | undefined = undefined;
  discardWorktree: (() => Promise<void>) | undefined = undefined;
  suspendWorktree: (() => void) | undefined = undefined;
  prepareRecoveryModel: ((selection: ModelRoute, current: () => boolean) => Promise<void>) | undefined = undefined;
  /** In-memory route binding; never serialized with message payload or credentials. */
  beforeFirstInput: (() => Promise<void>) | undefined = undefined;
  onFirstInputAccepted: (() => Promise<void>) | undefined = undefined;
}

export type NewSessionCreationStatus = 'running' | 'waiting-connection' | 'create-failed' | 'enqueue-failed';

export type NewSessionDeleteResult = 'confirmed' | 'rejected' | 'unknown' | 'unavailable';

export type NewSessionFailureKind = 'none' | 'worktree' | 'model' | 'unknown' | 'create' | 'enqueue';

export class NewSessionModelUnavailable extends Error {
  constructor(message: string) { super(message); }
}

export class NewSessionRecoveryPresentation {
  status: NewSessionCreationStatus | '' = '';
  failureKind: NewSessionFailureKind = 'none';
  worktreeUnavailableReason: WorktreeUnavailableReason | undefined = undefined;
  error: string = '';
  firstMessageClientId: string = '';
  canRetry: boolean = false;
  canReturnToEdit: boolean = false;
  canUseProjectDirectory: boolean = false;
  canDelete: boolean = false;
  canChangeModel: boolean = false;
}

export class NewSessionCreationTask {
  hostCreateAttempted: boolean = false;
  worktreeSettling: boolean = false;
  deleteOutcomeUnknown: boolean = false;
  failureKind: NewSessionFailureKind = 'none';
  worktreeUnavailableReason: WorktreeUnavailableReason | undefined = undefined;
  sessionId: string = '';
  deviceId: string = '';
  status: NewSessionCreationStatus = 'running';
  error: string = '';
  firstMessageClientId: string = '';
  firstMessageText: string = '';
  firstMessageImages: RemoteImageRef[] = [];
  firstMessageFiles: RemoteSerializedAttachment[] = [];
  session: RemoteSession = new RemoteSession();
  params: NewSessionCreationParams = new NewSessionCreationParams();
  temporaryTopicRequested: boolean = false;
  temporaryTopicHandedOff: boolean = false;
  /** 任务被全局清理后，旧订阅 Promise 不能再为新账号/新页面排队退订。 */
  lifecycleGeneration: number = 0;
  firstInputAcceptanceStarted: boolean = false;
}

class NewSessionExactProbeResult {
  status: string = 'unknown'; // found | missing | unknown
  session: Record<string, Object> | undefined = undefined;
}

/** create-failed 返回新建页时的一次性草稿；不落盘，也不改变远端状态。 */
export class NewSessionEditDraft {
  collabDraft?: OrcaWorkerDraft;
  voiceDictation: boolean = false;
  attachments: NewSessionAttachments | null = null;
  deviceId: string = '';
  agentKind: string = 'claude-code';
  workspaceKind: string = 'dialogue';
  workingDir: string = '';
  model: string = '';
  providerId: string = '';
  agentDeviceId: string = '';
  pluginEngineKey: string = '';
  effort: string = '';
  permissionMode: string = '';
  planModeEnabled: boolean = false;
  fastMode: boolean = false;
  fastModeTier: string = '';
  text: string = '';
  images: RemoteImageRef[] = [];
  files: RemoteSerializedAttachment[] = [];
}

export class NewSessionCreationStore {
  private unsupportedAtomicEpochs: Map<string, string> = new Map();
  private client: DlClient | undefined = undefined;
  private tasksStore: TaskStore | undefined = undefined;
  private inputQueue: InputQueueStore | undefined = undefined;
  private messages: MessageStore | undefined = undefined;
  private linkOpener: ((deviceId: string) => Promise<void>) | undefined = undefined;
  private targetReady: (deviceId: string) => boolean = (_deviceId: string): boolean => true;
  private foreground: boolean = true;
  private temporaryTopics: Set<NewSessionCreationTask> = new Set();
  private tasks: Map<string, NewSessionCreationTask> = new Map();
  private listeners: Array<() => void> = [];
  private editDraft: NewSessionEditDraft | null = null;
  /** ACK 丢失也必须最终退订；清理项跨 stop 保留到下一次 online。 */
  private pendingTopicRemovals: Map<string, Set<string>> = new Map();
  private topicRemovalInFlight: Map<string, number> = new Map();
  private topicRemovalEpochs: Map<string, number> = new Map();
  private nextTopicRemovalEpoch: number = 0;
  private topicRemovalRetryTimers: Map<string, number> = new Map();
  /** 账号切换/停止清理会推进此代次，围住所有临时 topic 异步回调。 */
  private lifecycleGeneration: number = 0;

  /** Only the exact first-input receipt may commit a prepared routing decision. */
  noteInputAccepted(deviceId: string, sessionId: string, clientId: string): void {
    const task = this.tasks.get(sessionId);
    if (task === undefined || task.deviceId !== deviceId || task.firstMessageClientId !== clientId
      || !this.isCurrent(task) || task.firstInputAcceptanceStarted) return;
    const accepted = task.params.onFirstInputAccepted;
    if (accepted === undefined) return;
    task.firstInputAcceptanceStarted = true;
    // A routing-note/commit failure cannot turn an accepted user message into a resend.
    void accepted().catch((): void => {});
  }

  attach(
    client: DlClient,
    tasksStore: TaskStore,
    inputQueue: InputQueueStore,
    messages: MessageStore,
    linkOpener: (deviceId: string) => Promise<void>,
    targetReady: (deviceId: string) => boolean = (_deviceId: string): boolean => true,
  ): void {
    if (this.client !== client) this.unsupportedAtomicEpochs.clear();
    this.client = client;
    this.tasksStore = tasksStore;
    this.inputQueue = inputQueue;
    this.messages = messages;
    this.linkOpener = linkOpener;
    this.targetReady = targetReady;
  }

  attachmentAccess: NewSessionAttachmentAccess = new NewSessionAttachmentAccess();

  onChanged(listener: () => void): () => void {
    this.listeners.push(listener);
    return () => {
      const index = this.listeners.indexOf(listener);
      if (index >= 0) this.listeners.splice(index, 1);
    };
  }

  private notify(): void {
    for (let i = 0; i < this.listeners.length; i++) this.listeners[i]();
  }

  hasBackgroundCreation(): boolean {
    for (const task of this.tasks.values()) {
      if (task.status === 'running') return true;
    }
    return false;
  }

  private orcaFailures: Map<string, string> = new Map();

  takeOrcaFailure(device: string, session: string): string {
    const key = JSON.stringify([device, session]);
    const error = this.orcaFailures.get(key) ?? '';
    this.orcaFailures.delete(key);
    return error;
  }

  getTask(sessionId: string): NewSessionCreationTask | null {
    return this.tasks.get(sessionId) ?? null;
  }

  getRecoveryPresentation(sessionId: string): NewSessionRecoveryPresentation {
    const presentation = new NewSessionRecoveryPresentation();
    const task = this.tasks.get(sessionId);
    if (task === undefined) return presentation;
    presentation.status = task.status;
    presentation.failureKind = task.failureKind;
    presentation.worktreeUnavailableReason = task.worktreeUnavailableReason;
    presentation.error = task.error;
    presentation.firstMessageClientId = task.firstMessageClientId;
    presentation.canRetry = task.status === 'create-failed' && !task.deleteOutcomeUnknown && !task.worktreeSettling;
    presentation.canReturnToEdit = presentation.canRetry;
    presentation.canDelete = task.status === 'create-failed' && !task.worktreeSettling;
    presentation.canUseProjectDirectory = presentation.canRetry && task.failureKind === 'worktree'
      && !task.hostCreateAttempted;
    presentation.canChangeModel = presentation.canRetry && task.failureKind === 'model'
      && !task.hostCreateAttempted && task.params.prepareRecoveryModel !== undefined;
    return presentation;
  }

  shouldBlockSessionSync(sessionId: string): boolean {
    const status = this.tasks.get(sessionId)?.status ?? '';
    return status === 'running' || status === 'waiting-connection' || status === 'create-failed';
  }

  restoreDurableCreations(bind: (params: NewSessionCreationParams) => void): void {
    for (const row of this.inputQueue?.creationRecords() ?? []) {
      if (this.tasks.has(row.sessionId)) continue;
      const intent = readNewSessionCreationIntent(row.creation, row.sessionId);
      const item = parseQueuedInputItem(row.item);
      if (intent === null || item === null) continue;
      const params = new NewSessionCreationParams();
      params.intent = intent; params.deviceId = row.deviceId; params.session = intent.session;
      params.orcaEnable = intent.orcaEnable;
      params.createOptions = intent.createOptions; params.planModeArm = intent.planModeArm;
      params.firstMessageClientId = item.clientId; params.firstMessageText = item.text;
      params.firstMessageImages = item.images; params.firstMessageFiles = item.files;
      if (!row.firstAccepted) {
        const attachments = NewSessionAttachments.fromCreationPreview(row.deviceId, item.images, item.files);
        attachments.restoreTransferIds(row.item['uploadIds']);
        attachments.failureText = '无法准备待发送的附件，请重试';
        params.attachments = attachments;
      }
      bind(params);
      this.inputQueue?.restoreCreationFollowers(row.deviceId, row.sessionId);
      this.start(params);
    }
  }

  private durableRecord(task: NewSessionCreationTask): PersistedInput | undefined {
    return this.inputQueue?.creationRecord(task.deviceId, task.sessionId, task.firstMessageClientId);
  }

  private checkpoint(task: NewSessionCreationTask): void {
    const intent = task.params.intent;
    if (intent === null) return;
    intent.session = task.session;
    intent.createOptions = task.params.createOptions;
    intent.planModeArm = task.params.planModeArm;
    intent.failure = task.status === 'create-failed' ? task.failureKind : '';
    intent.failureKind = task.failureKind;
    intent.worktreeUnavailableReason = task.worktreeUnavailableReason;
    intent.deletePending = task.deleteOutcomeUnknown;
    this.inputQueue?.updateCreation(task.deviceId, task.sessionId, task.firstMessageClientId, JSON.stringify(intent));
  }

  start(params: NewSessionCreationParams): void {
    if (params.deviceId.length === 0 || params.session.id.length === 0
      || params.firstMessageClientId.length === 0 || this.tasks.has(params.session.id)) return;
    if (params.intent !== null
      && this.inputQueue?.creationRecord(params.deviceId, params.session.id, params.firstMessageClientId) === undefined) return;
    params.attachments?.claim();
    params.session.pendingLocalCreation = true;
    const task = new NewSessionCreationTask();
    task.sessionId = params.session.id;
    task.deviceId = params.deviceId;
    task.firstMessageClientId = params.firstMessageClientId;
    task.firstMessageText = params.firstMessageText;
    task.firstMessageImages = params.firstMessageImages.slice();
    task.firstMessageFiles = params.firstMessageFiles.slice();
    task.session = params.session;
    task.params = params;
    task.lifecycleGeneration = this.lifecycleGeneration;
    const intent = params.intent;
    if (intent !== null) {
      task.hostCreateAttempted = intent.createAttempted;
      task.deleteOutcomeUnknown = intent.deletePending;
      task.worktreeUnavailableReason = intent.worktreeUnavailableReason;
      if (intent.failure || intent.deletePending) {
        task.status = 'create-failed';
        task.error = intent.deletePending ? '任务删除状态尚未确认'
          : intent.failureKind === 'worktree' ? '无法为此项目创建 worktree'
          : intent.failureKind === 'model' ? '所选模型不可用，请重新选择' : '任务创建尚未完成，请核对后重试';
        const kind = intent.failureKind;
        if (kind === 'worktree' || kind === 'model' || kind === 'unknown' || kind === 'create' || kind === 'enqueue') {
          task.failureKind = kind;
        }
      }
    }
    this.tasks.set(task.sessionId, task);
    this.tasksStore?.upsertSession(task.deviceId, task.session);
    if (this.durableRecord(task)?.firstAccepted !== true) this.inputQueue?.seedOptimisticText(
      task.deviceId,
      task.session,
      task.firstMessageText,
      task.firstMessageImages,
      task.firstMessageClientId,
      false,
      task.firstMessageFiles,
    );
    if (task.status === 'running' && task.params.legacyPlanRestore.length === 0 && !this.creationReady(task)) {
      task.status = 'waiting-connection';
    }
    this.notify();
    if (task.status !== 'running') return;
    if (task.hostCreateAttempted) void this.recoverAfterExactProbe(task, 'retry');
    else void this.run(task);
  }

  private creationReady(task: NewSessionCreationTask): boolean {
    const executionDevice = task.session.agentKind === 'acp' ? task.session.agentDeviceId : '';
    return this.targetReady(task.deviceId)
      && (task.params.intent === null || !executionDevice || executionDevice === task.deviceId || this.targetReady(executionDevice));
  }

  onCreationTargetReady(deviceId: string): void {
    if (!this.targetReady(deviceId)) return;
    this.tasks.forEach((task: NewSessionCreationTask): void => {
      if ((task.deviceId !== deviceId && task.session.agentDeviceId !== deviceId)
        || task.status !== 'waiting-connection' || !this.creationReady(task)) return;
      this.beginRecovery(task);
      void this.recoverAfterExactProbe(task, 'retry');
    });
  }

  async useProjectDirectory(deviceId: string, sessionId: string): Promise<boolean> {
    const task = this.tasks.get(sessionId);
    if (task === undefined || task.deviceId !== deviceId || !this.getRecoveryPresentation(sessionId).canUseProjectDirectory) {
      return false;
    }
    const reason = task.worktreeUnavailableReason;
    this.beginRecovery(task);
    try {
      await task.params.discardWorktree?.();
      if (!this.isCurrent(task)) return false;
      if (task.params.intent !== null) {
        if (task.params.intent.worktreePath) {
          const previous = task.params.createOptions;
          const options: Record<string, Object> = {};
          for (const key of Object.keys(previous)) {
            if (key !== 'projectDir') options[key] = previous[key];
          }
          options['workingDir'] = readStr(previous, 'projectDir');
          task.params.createOptions = options;
        }
        task.params.intent.worktree = undefined; task.params.intent.worktreePath = '';
      }
      task.params.prepareWorktree = undefined;
      task.params.finishWorktree = undefined;
      task.params.discardWorktree = undefined;
      task.params.cancelRuntime?.();
      this.checkpoint(task);
      void this.recoverAfterExactProbe(task, 'retry');
      return true;
    } catch (error) {
      if (this.isCurrent(task)) {
        task.status = 'create-failed';
        task.failureKind = 'worktree';
        task.worktreeUnavailableReason = reason;
        task.error = safeErrorMessage(error);
        this.notify();
      }
      return false;
    }
  }

  async changeFailedCreationModel(deviceId: string, sessionId: string, selection: ModelRoute): Promise<boolean> {
    const task = this.tasks.get(sessionId);
    if (task === undefined || task.deviceId !== deviceId || !this.getRecoveryPresentation(sessionId).canChangeModel) {
      return false;
    }
    const prepare = task.params.prepareRecoveryModel;
    if (prepare === undefined) return false;
    this.beginRecovery(task);
    try {
      await prepare(selection, (): boolean => this.isCurrent(task));
      if (!this.isCurrent(task)) return false;
      task.params.cancelRuntime?.();
      task.params.prepareRuntime = undefined;
      if (task.params.intent !== null) task.params.intent.routeId = '';
      this.checkpoint(task);
      void this.run(task);
      return true;
    } catch (error) {
      if (this.isCurrent(task)) {
        task.status = 'create-failed';
        task.failureKind = 'model';
        task.error = safeErrorMessage(error);
        this.notify();
      }
      return false;
    }
  }

  async deleteFailedCreation(deviceId: string, sessionId: string): Promise<NewSessionDeleteResult> {
    const task = this.tasks.get(sessionId);
    if (task === undefined || task.deviceId !== deviceId || !this.getRecoveryPresentation(sessionId).canDelete) {
      return 'unavailable';
    }
    const failureKind = task.failureKind, error = task.error, worktreeReason = task.worktreeUnavailableReason;
    this.beginRecovery(task);
    let result: NewSessionDeleteResult = 'unknown';
    try {
      const probe = task.hostCreateAttempted ? await this.probeCreatedSessionForRecovery(task) : undefined;
      if (!this.isCurrent(task)) return 'unavailable';
      if (probe === undefined || probe.status === 'missing') {
        await task.params.discardWorktree?.();
        if (!this.isCurrent(task)) return 'unavailable';
      } else if (probe.status === 'found' && this.tasksStore !== undefined) {
        const patch = new SessionMetaPatch();
        patch.status = 'deleted';
        task.deleteOutcomeUnknown = true;
        this.checkpoint(task);
        const outcome = await this.tasksStore.patchSessionOutcome(deviceId, sessionId, patch);
        if (!this.isCurrent(task)) return 'unavailable';
        result = outcome.state;
        if (result === 'rejected') task.deleteOutcomeUnknown = false;
        if (result !== 'confirmed') return result;
      } else {
        return result;
      }
      if (result === 'confirmed') this.inputQueue?.releaseCreation(deviceId, sessionId, task.firstMessageClientId);
      else this.inputQueue?.discardReserved(deviceId, sessionId, task.firstMessageClientId);
      this.inputQueue?.takeDeferred(sessionId);
      task.params.attachments?.cancel();
      try { task.params.releaseAssets?.(); } catch (_) {}
      this.dismiss(sessionId, true, false);
      return 'confirmed';
    } catch (_) {
      return 'unknown';
    } finally {
      if (this.isCurrent(task)) {
        task.status = 'create-failed';
        task.failureKind = result === 'unknown' ? 'unknown' : failureKind;
        task.worktreeUnavailableReason = worktreeReason;
        task.error = error;
        this.checkpoint(task);
        this.notify();
      }
    }
  }

  retry(sessionId: string): void {
    const task = this.tasks.get(sessionId);
    if (task === undefined || !this.getRecoveryPresentation(sessionId).canRetry) return;
    task.params.cancelRuntime?.();
    this.beginRecovery(task);
    void this.recoverAfterExactProbe(task, 'retry');
  }

  /** 返回编辑前必须先确认远端 exact id 不存在；不确定时保留失败态，禁止盲删。 */
  async returnToEdit(
    sessionId: string,
    additionalText: string = '',
    additionalImages: RemoteImageRef[] = [],
    additionalFiles: RemoteSerializedAttachment[] = [],
  ): Promise<string> {
    const task = this.tasks.get(sessionId);
    if (task === undefined || !this.getRecoveryPresentation(sessionId).canReturnToEdit) return 'cancelled';
    this.beginRecovery(task);
    return this.recoverAfterExactProbe(
      task, 'edit', additionalText, additionalImages, additionalFiles);
  }

  private beginRecovery(task: NewSessionCreationTask): void {
    task.status = 'running';
    task.failureKind = 'none';
    task.worktreeUnavailableReason = undefined;
    task.error = '';
    task.session.pendingLocalCreation = true;
    this.tasksStore?.upsertSession(task.deviceId, task.session);
    this.inputQueue?.clearLocalFailure(task.firstMessageClientId);
    this.notify();
  }

  private async recoverAfterExactProbe(
    task: NewSessionCreationTask,
    intent: string,
    additionalText: string = '',
    additionalImages: RemoteImageRef[] = [],
    additionalFiles: RemoteSerializedAttachment[] = [],
  ): Promise<string> {
    let probe: NewSessionExactProbeResult;
    if (task.hostCreateAttempted) probe = await this.probeCreatedSessionForRecovery(task);
    else { probe = new NewSessionExactProbeResult(); probe.status = 'missing'; }
    if (!this.isCurrent(task)) return 'cancelled';
    if (task.params.intent !== null && probe.status === 'unknown' && !this.creationReady(task)) {
      task.status = 'waiting-connection';
      this.notify();
      return 'unknown';
    }
    const action = decideNewSessionRecoveryAction(intent, probe.status);
    if (action === 'hold') {
      task.status = 'create-failed';
      task.failureKind = 'unknown';
      task.error = '暂时无法确认电脑上是否已经创建该任务，请稍后重试';
      this.inputQueue?.markLocalFailure(
        task.sessionId, task.firstMessageClientId, task.error, task.deviceId);
      this.notify();
      return 'unknown';
    }
    if (action === 'edit') {
      try {
        await task.params.discardWorktree?.();
      } catch (_) {
        if (!this.isCurrent(task)) return 'cancelled';
        task.status = 'create-failed';
        task.failureKind = 'unknown';
        task.error = 'Worktree 清理尚未确认，草稿已保留';
        this.notify();
        return 'unknown';
      }
      if (!this.isCurrent(task)) return 'cancelled';
      this.foldDeferredIntoTask(task);
      this.stashTaskForEdit(task, additionalText, additionalImages, additionalFiles);
      this.dismiss(task.sessionId, true);
      return 'edit';
    }
    if (task.params.intent !== null && action === 'create') {
      if (this.durableRecord(task)?.sendStarted || this.durableRecord(task)?.firstAccepted) {
        task.status = 'create-failed'; task.failureKind = 'unknown';
        task.error = '电脑上的任务已不存在，请核对后处理';
        this.checkpoint(task);
        this.notify();
        return 'unknown';
      }
      task.hostCreateAttempted = false;
      task.params.intent.createAttempted = false;
      task.params.intent.atomicAttempted = false;
      try { this.checkpoint(task); } catch (error) {
        task.status = 'create-failed'; task.failureKind = 'unknown'; task.error = safeErrorMessage(error);
        this.notify();
        return 'unknown';
      }
    }
    void this.run(task, action === 'resume' ? probe.session : undefined);
    return action;
  }

  private stashTaskForEdit(
    task: NewSessionCreationTask,
    additionalText: string,
    additionalImages: RemoteImageRef[],
    additionalFiles: RemoteSerializedAttachment[],
  ): void {
    const draft = new NewSessionEditDraft();
    if (!task.params.intent?.collabApplied) draft.collabDraft = task.params.intent?.collabDraft;
    draft.attachments = task.params.attachments;
    draft.deviceId = task.deviceId;
    draft.agentKind = task.session.agentKind === 'cc' ? 'claude-code' : task.session.agentKind;
    draft.workspaceKind = task.session.workspaceKind;
    draft.workingDir = task.session.workingDir;
    draft.model = task.session.model;
    draft.providerId = task.session.providerId;
    draft.agentDeviceId = task.session.agentDeviceId;
    if (draft.agentKind === 'acp') draft.pluginEngineKey = pluginEngineKey(draft.providerId);
    draft.effort = task.session.effort;
    draft.permissionMode = task.params.legacyPlanRestore.length > 0
      ? task.params.legacyPlanRestore : task.session.permissionMode;
    draft.planModeEnabled = task.session.planModeEnabled;
    draft.fastMode = task.session.fastMode;
    draft.fastModeTier = task.session.fastModeTier;
    draft.text = task.firstMessageText;
    draft.voiceDictation = this.durableRecord(task)?.item['voiceDictation'] === true;
    const extra = additionalText.trim();
    if (extra.length > 0) {
      draft.text = draft.text.length > 0 ? `${draft.text}\n\n${extra}` : extra;
    }
    draft.images = task.firstMessageImages.slice(task.params.attachments?.images.length ?? 0).concat(additionalImages);
    draft.files = task.firstMessageFiles.slice(task.params.attachments?.files.length ?? 0).concat(additionalFiles);
    if (draft.images.some((ref: RemoteImageRef): boolean => ref.url.startsWith('file://')) ||
      draft.files.some((ref: RemoteSerializedAttachment): boolean => ref.path.startsWith('file://'))) {
      const tray = NewSessionAttachments.fromCreationPreview(task.deviceId, draft.images, draft.files);
      if (draft.attachments) {
        tray.images = draft.attachments.images.concat(tray.images);
        tray.files = draft.attachments.files.concat(tray.files);
      }
      draft.attachments = tray;
      draft.images = []; draft.files = [];
    }
    this.editDraft = draft;
  }

  consumeEditDraft(): NewSessionEditDraft | null {
    const draft = this.editDraft;
    this.editDraft = null;
    return draft;
  }

  /** create-failed 返回编辑：删除只存在于本地的任务与投影。 */
  dismiss(sessionId: string, removeSyntheticSession: boolean, discardFirst: boolean = true): void {
    const task = this.tasks.get(sessionId);
    if (task === undefined) return;
    this.cancelStart(task);
    task.params.cancelRuntime?.();
    this.tasks.delete(sessionId);
    this.releaseTemporaryTopic(task);
    if (removeSyntheticSession) {
      this.tasksStore?.removeLocalSession(task.deviceId, sessionId);
      this.inputQueue?.clearSession(sessionId, task.deviceId);
      if (discardFirst) this.inputQueue?.discardReserved(task.deviceId, sessionId, task.firstMessageClientId);
    }
    this.notify();
  }

  /** enqueue-failed 草稿已被详情页接回 Composer，任务状态可安全清理。 */
  finishDraftHandoff(sessionId: string): void {
    const task = this.tasks.get(sessionId);
    if (task === undefined) return;
    task.params.cancelRuntime?.();
    this.tasks.delete(sessionId);
    this.releaseTemporaryTopic(task);
    this.notify();
  }

  /**
   * 清理应用级创建任务。
   *
   * 同账号的普通断线可以保留待退订 topic，待下一次 online 补偿；登出时调用方
   * 已经停止旧 socket，则必须丢弃这些旧账号的退订请求，不能让新账号复用同一
   * deviceId 时误操作旧 lease。
   */
  clearAll(preserveTopicRemovals: boolean = true): void {
    const tasks: NewSessionCreationTask[] = [];
    this.tasks.forEach((task: NewSessionCreationTask) => tasks.push(task));
    // 先释放仍由当前 Store 持有的临时 lease，再推进代次；已经 handoff 的任务由
    // 正式 MessageStore owner 管理，不应在这里抢退订。
    for (let i = 0; i < tasks.length; i++) {
      tasks[i].params.cancelRuntime?.();
      tasks[i].params.attachments?.cancel();
      if (!tasks[i].temporaryTopicHandedOff) this.releaseTemporaryTopic(tasks[i]);
    }
    this.temporaryTopics.clear();
    this.lifecycleGeneration += 1;
    this.editDraft = null;
    this.tasks.clear();
    for (let i = 0; i < tasks.length; i++) {
      if (tasks[i].session.pendingLocalCreation) {
        this.tasksStore?.removeLocalSession(tasks[i].deviceId, tasks[i].sessionId);
      }
    }
    if (!preserveTopicRemovals) {
      this.topicRemovalRetryTimers.forEach((timer: number) => clearTimeout(timer));
      this.topicRemovalRetryTimers.clear();
      // 在途 unsubscribe 的 finally/catch 通过 epoch map 失效，不得触碰新账号状态。
      this.pendingTopicRemovals.clear();
      this.topicRemovalInFlight.clear();
      this.topicRemovalEpochs.clear();
    }
    this.notify();
  }

  /** Relay 恢复后补做 ACK 丢失/stop 窗口内没能完成的 topic 清理。 */
  onRelayOnline(): void {
    const deviceIds: string[] = [];
    this.pendingTopicRemovals.forEach((_topics: Set<string>, deviceId: string) => {
      deviceIds.push(deviceId);
    });
    for (let i = 0; i < deviceIds.length; i++) this.flushTopicRemovals(deviceIds[i]);
  }

  private isCurrent(task: NewSessionCreationTask): boolean {
    return this.tasks.get(task.sessionId) === task;
  }

  private isCurrentLifecycle(task: NewSessionCreationTask): boolean {
    return task.lifecycleGeneration === this.lifecycleGeneration;
  }

  private async run(
    task: NewSessionCreationTask,
    confirmedSession: Record<string, Object> | undefined = undefined,
  ): Promise<void> {
    let worktreeStarted = false;
    let sessionClaimed = confirmedSession !== undefined;
    try {
      const initial = this.durableRecord(task);
      let alreadyAccepted = initial?.firstAccepted === true;
      if (!alreadyAccepted && confirmedSession && task.params.intent?.atomicAttempted) {
        const status = readStr(confirmedSession, 'status');
        if (status === 'archived' || status === 'deleted') {
          await this.finishInactiveCreation(task, status, confirmedSession);
          return;
        }
        const verdict = await this.probeFirstMessageDelivery(task);
        if (!this.isCurrent(task)) return;
        if (verdict === 'unknown') throw new Error('首条消息状态尚未确认，请核对任务内容');
        if (verdict !== 'missing') {
          alreadyAccepted = true;
          this.inputQueue?.acceptCreationFirst(task.deviceId, task.sessionId, task.firstMessageClientId);
          this.noteInputAccepted(task.deviceId, task.sessionId, task.firstMessageClientId);
        }
      }
      if (!alreadyAccepted && !initial?.sendStarted && task.params.attachments !== null) {
        const batch = task.params.attachments;
        const save = (): void => this.inputQueue?.updateReservedAttachments(task.deviceId, task.sessionId,
          task.firstMessageClientId, batch.previewImages(), batch.previewFiles(), batch.transferIds());
        save();
        await batch.prepare((): boolean => this.isCurrent(task), this.attachmentAccess, save);
        if (!this.isCurrent(task)) return;
        task.firstMessageImages = task.params.attachments.previewImages();
        task.firstMessageFiles = task.params.attachments.previewFiles();
        task.params.firstMessageImages = task.firstMessageImages;
        task.params.firstMessageFiles = task.firstMessageFiles;
        this.inputQueue?.updateReservedAttachments(task.deviceId, task.sessionId, task.firstMessageClientId,
          task.firstMessageImages, task.firstMessageFiles);
        this.inputQueue?.seedOptimisticText(task.deviceId, task.session, task.firstMessageText,
          task.firstMessageImages, task.firstMessageClientId, true, task.firstMessageFiles);
      }
      if (this.linkOpener !== undefined) await this.linkOpener(task.deviceId);
      if (!this.isCurrent(task)) return;
      if (!alreadyAccepted && task.params.prepareRuntime !== undefined) {
        await task.params.prepareRuntime((): boolean => this.isCurrent(task));
        if (!this.isCurrent(task)) return;

      }
      // 会话页尚处于 sync guard 时先登记 topic，避免首 turn 事件落在订阅空窗。
      this.subscribeTemporaryTopic(task);
      if (!sessionClaimed && task.params.prepareWorktree !== undefined) {
        worktreeStarted = true;
        task.worktreeSettling = true;
        const path = await task.params.prepareWorktree((): boolean => this.isCurrent(task));
        if (!this.isCurrent(task)) return;
        if (task.params.intent !== null) task.params.intent.worktreePath = path;
        if (task.params.createOptions['workingDir'] !== path) {
          task.params.createOptions = worktreeCreateOptions(task.params.createOptions, path);
        }
        this.checkpoint(task);
      }
      if (task.session.workspaceKind === 'dialogue' && !task.session.agentDeviceId
        && task.session.agentKind !== 'acp' && task.params.prepareWorktree === undefined) {
        task.params.createOptions['deferRuntimeStart'] = true;
      }
      const atomic = !alreadyAccepted && !initial?.sendStarted && initial !== undefined && !task.params.beforeFirstInput
        && !task.params.legacyPlanRestore && !confirmedSession ? await this.createAndEnqueue(task) : undefined;
      if (!this.isCurrent(task)) return;
      if (atomic !== undefined) {
        const status = readStr(atomic, 'status');
        if (status === 'deleted' || status === 'archived') {
          worktreeStarted = false;
          await this.finishInactiveCreation(task, status, exactNewSessionRecord(atomic['session'], task.sessionId));
          return;
        }
        alreadyAccepted = true;
      }
      const created = confirmedSession ?? atomic ?? await this.createSessionIdempotent(task);
      sessionClaimed = true;
      task.params.prepareRuntime = undefined;
      if ((worktreeStarted || task.params.intent?.worktree !== undefined) && task.params.finishWorktree !== undefined) {
        worktreeStarted = false;
        try { await task.params.finishWorktree(true); } catch (_) {
          // The host owns this worktree after session creation, regardless of local ledger availability.
        } finally { task.worktreeSettling = false; }
      }
      if (!this.isCurrent(task)) return;
      await this.adoptCreatedSession(task, created, confirmedSession ?? exactNewSessionRecord(created['session'], task.sessionId));
      if (!this.isCurrent(task)) return;
      if (task.params.orcaEnable && !task.params.intent?.collabApplied) {
        let failure = atomic ? readStr(atomic, 'orcaError') : '';
        if (!atomic && task.session.orcaRole !== 'lead') {
          try {
            await this.invoke(task, 'maker:session:enable-orca', [task.sessionId, task.params.orcaEnable],
              ORCA_WORKER_START_TIMEOUT_MS);
          } catch (error) {
            if (!this.isCurrent(task)) return;
            if (!this.creationReady(task)) throw error as Error;
            failure = safeErrorMessage(error);
            if (/TIMEOUT|timed out/i.test(failure)) {
              const workers = await this.invoke(task, 'local-db:orca-workflows:list-workers-by-lead', [task.sessionId]);
              if (Array.isArray(workers) && workers.length > 0) failure = '';
            }
          }
        }
        if (!this.isCurrent(task)) return;
        if (failure) this.orcaFailures.set(JSON.stringify([task.deviceId, task.sessionId]), failure);
        if (task.params.intent) {
          task.params.intent.collabApplied = true;
          this.checkpoint(task);
        }
        this.notify();
      }
      if (!alreadyAccepted && !initial?.sendStarted && task.params.beforeFirstInput !== undefined) await task.params.beforeFirstInput();
      if (!this.isCurrent(task)) return;

      if (!alreadyAccepted && !initial?.sendStarted && task.params.planModeArm) {
        try {
          await this.invoke(task, 'maker:set-plan-mode', [task.sessionId, true]);
        } catch (e) {
          // 新协议计划模式是 best-effort；失败降级为普通首条发送。
        }
      }
      if (!this.isCurrent(task)) return;

      if (!alreadyAccepted) this.inputQueue?.seedOptimisticText(
        task.deviceId,
        task.session,
        task.firstMessageText,
        task.firstMessageImages,
        task.firstMessageClientId,
        true,
        task.firstMessageFiles,
      );
      try {
        if (!alreadyAccepted) {
          if (initial?.sendStarted && !this.inputQueue?.canRetryInputDelivery(
            task.sessionId, task.firstMessageClientId, task.deviceId)) {
            throw new Error('NEW_SESSION_FIRST_INPUT_UNCONFIRMED');
          }
          await this.inputQueue?.retry(task.deviceId, task.sessionId, task.firstMessageClientId);
          if (task.params.intent !== null && this.durableRecord(task)?.firstAccepted !== true) {
            throw new Error('NEW_SESSION_FIRST_INPUT_UNCONFIRMED');
          }
        }
        if (!this.isCurrent(task)) return;
      } catch (enqueueError) {
        if (task.params.intent !== null && !this.creationReady(task)) {
          throw new DlError('NOT_CONNECTED', '等待电脑连接后发送首条消息', false);
        }
        const verdict = await this.probeFirstMessageDelivery(task);
        if (!this.isCurrent(task)) return;
        if (verdict === 'queued') {
          this.inputQueue?.clearLocalFailure(task.firstMessageClientId);
          this.inputQueue?.acceptCreationFirst(task.deviceId, task.sessionId, task.firstMessageClientId);
          this.noteInputAccepted(task.deviceId, task.sessionId, task.firstMessageClientId);
        } else if (verdict === 'applied') {
          this.inputQueue?.resolveAppliedDelivery(
            task.sessionId, task.firstMessageClientId, task.deviceId);
          this.inputQueue?.acceptCreationFirst(task.deviceId, task.sessionId, task.firstMessageClientId);
          this.noteInputAccepted(task.deviceId, task.sessionId, task.firstMessageClientId);
        } else {
          const message = verdict === 'missing'
            ? '首条消息尚未送达，请先核对任务内容后再重新发送'
            : '首条消息状态尚未确认，请先核对任务内容，避免重复发送';
          if (task.params.intent !== null) throw new Error(message);
          await this.failEnqueue(task, message);
          return;
        }
      }
      if (!this.isCurrent(task)) return;

      if (task.params.legacyPlanRestore.length > 0) {
        try {
          await this.invoke(task, 'maker:set-permission-mode',
            [task.sessionId, task.params.legacyPlanRestore]);
        } catch (e) {
          // 旧协议计划权限恢复为 best-effort，不反转已成功的首条发送。
        }
      }
      if (!this.isCurrent(task)) return;
      // 远端任务已成立：把 topic 直接交给详情页正式 owner，避免补偿 unsubscribe
      // 在其 subscribe 之后晚到，误退掉仍在使用的同名 topic。
      if (alreadyAccepted && this.inputQueue?.hasStartedCreationFollowers(task.deviceId, task.sessionId)) {
        await this.inputQueue.refresh(task.deviceId, task.sessionId);
        if (!this.isCurrent(task)) return;
      }
      task.temporaryTopicHandedOff = true;
      task.session.pendingLocalCreation = false;
      this.tasksStore?.completeLocalCreation(task.deviceId, task.sessionId);
      this.tasks.delete(task.sessionId);
      this.notify();
      this.finishTemporaryTopicHandoff(task);
      this.inputQueue?.enableDeferredDispatch(task.deviceId, task.session);
      if (task.params.intent !== null) {
        try { task.params.releaseAssets?.(); } catch (_) {}
        this.inputQueue?.releaseFinishedCreation(task.deviceId, task.sessionId, task.firstMessageClientId);
      }
    } catch (error) {
      if (!this.isCurrent(task)) return;
      this.releaseTemporaryTopic(task);
      if (task.params.legacyPlanRestore.length === 0
        && (task.params.intent !== null || (!sessionClaimed && task.params.prepareWorktree === undefined))
        && !this.creationReady(task)
        && isTransientNewSessionError(error)) {
        this.cancelStart(task);
        task.status = 'waiting-connection';
        this.notify();
        return;
      }
      const message = safeErrorMessage(error);
      if (sessionClaimed && task.params.intent === null) {
        await this.failEnqueue(task, message);
        return;
      }
      this.cancelStart(task);
      task.status = 'create-failed';
      task.worktreeUnavailableReason = error instanceof WorktreeTargetUnavailable ? error.reason : undefined;
      task.failureKind = error instanceof WorktreeTargetUnavailable ? 'worktree'
        : error instanceof NewSessionModelUnavailable ? 'model' : task.hostCreateAttempted && isTransientNewSessionError(error) ? 'unknown' : 'create';
      task.error = message.length > 0 ? message : '新任务创建失败，请重试';
      try { this.checkpoint(task); } catch (_) {
        hilog.warn(0x0000, 'CindyNewSession', 'creation failure checkpoint failed');
      }
      this.inputQueue?.markLocalFailure(
        task.sessionId, task.firstMessageClientId, task.error, task.deviceId);
      this.notify();
    } finally {
      if (worktreeStarted && task.params.finishWorktree !== undefined) {
        try {
          if (task.params.intent === null || !task.params.intent.worktreePath) {
            await task.params.finishWorktree(sessionClaimed);
          } else task.params.suspendWorktree?.();
        } catch (_) {
        } finally {
          task.worktreeSettling = false;
          if (this.isCurrent(task)) this.notify();
        }
      }
    }
  }

  private async finishInactiveCreation(task: NewSessionCreationTask, status: string, session?: Record<string, Object>): Promise<void> {
    if (task.params.finishWorktree) {
      const path = task.params.intent?.worktreePath;
      const claimed = status === 'archived' && !!path && !!session && readStr(session, 'workingDir') === path;
      try {
        await task.params.finishWorktree(claimed);
      } finally {
        task.worktreeSettling = false;
      }
      if (!this.isCurrent(task)) return;
    }
    this.inputQueue?.releaseCreation(task.deviceId, task.sessionId, task.firstMessageClientId);
    this.dismiss(task.sessionId, true, false);
    if (session && readStr(session, 'status') === 'archived') this.tasksStore?.upsertSession(task.deviceId, parseSession(session));
    task.params.releaseAssets?.();
  }

  private async createAndEnqueue(task: NewSessionCreationTask): Promise<Record<string, Object> | undefined> {
    const epoch = this.client?.connectionIdentity(task.deviceId);
    if (epoch === undefined || this.unsupportedAtomicEpochs.get(task.deviceId) === epoch) return undefined;
    const record = this.durableRecord(task);
    if (!record || !this.inputQueue) throw new Error('NEW_SESSION_RESERVATION_MISSING');
    const request = JSON.parse(JSON.stringify(task.params.createOptions)) as Record<string, Object>;
    const first = JSON.parse(JSON.stringify(record.item)) as Record<string, Object>;
    const opts: Record<string, Object> = first['createOpts'] as Record<string, Object> ?? {};
    opts['planMode'] = task.params.planModeArm;
    first['createOpts'] = opts;
    applyInputLanguage(first);
    first['durableDelivery'] = true;
    if (task.params.orcaEnable && !task.params.intent?.collabApplied) request['orcaEnable'] = task.params.orcaEnable;
    request['id'] = task.sessionId;
    request['deferRuntimeStart'] = true;
    if (task.params.planModeArm) request['planMode'] = true;
    request['firstMessage'] = readStr(first, 'text').includes('://session/')
      ? await this.inputQueue.prepareReferences(task.deviceId, first) : first;
    const enqueue: Record<string, Object> = { 'sendAtMs': this.inputQueue.creationSendTime(task.deviceId, task.sessionId, task.firstMessageClientId) };
    request['enqueueOpts'] = enqueue;
    const authority = this.inputQueue.captureAuthorityEpoch(task.sessionId);
    let response: Record<string, Object>;
    try {
      response = await trackSessionStart(liveActivityKey(task.deviceId, task.sessionId), task.firstMessageClientId,
        (): Promise<Object | undefined> => this.invoke(task, DlChannels.CREATE_AND_ENQUEUE, [request]),
        (result: Object | undefined): boolean => {
          const reply = recordOrEmpty(result);
          const status = readStr(reply, 'status');
          return status === 'archived' || status === 'deleted' || isInputHeldByHost(reply['projection']);
        }) as Record<string, Object>;
    } catch (error) {
      const message = safeErrorMessage(error);
      if (/CHANNEL_NOT_ALLOWED|UNKNOWN_CHANNEL|no local IPC handler/.test(message)) {
        this.unsupportedAtomicEpochs.set(task.deviceId, epoch);
        return undefined;
      }
      if (message.includes('UNSUPPORTED_CAPABILITY')) return undefined;
      throw error as Error;
    }
    if (!response || readStr(response, 'sessionId') !== task.sessionId) throw new Error('电脑返回了不匹配的任务信息');
    const status = readStr(response, 'status');
    if (status === 'accepted') {
      this.inputQueue.acceptAtomicCreation(task.deviceId, task.sessionId, task.firstMessageClientId, response['projection'], authority);
      this.noteInputAccepted(task.deviceId, task.sessionId, task.firstMessageClientId);
    } else if (status !== 'deleted' && status !== 'archived') throw new Error('NEW_SESSION_FIRST_INPUT_UNCONFIRMED');
    return response;
  }

  private cancelStart(task: NewSessionCreationTask): void {
    cancelSessionStart(liveActivityKey(task.deviceId, task.sessionId), task.firstMessageClientId);
  }

  private async createSessionIdempotent(
    task: NewSessionCreationTask,
  ): Promise<Record<string, Object>> {
    beginSessionStart(liveActivityKey(task.deviceId, task.sessionId), task.firstMessageClientId);
    let lastError: Error = new Error('新任务创建失败');
    for (let attempt = 0; attempt < CREATE_ATTEMPTS; attempt++) {
      if (attempt > 0) {
        try {
          const existing = await this.probeCreatedSession(task);
          if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
          return existing;
        } catch (e) {
          if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
          // 同一预生成 id 的下一次 create 仍幂等；probe 不确定不换 id。
        }
        await creationDelay(CREATE_RETRY_BASE_DELAY_MS * Math.pow(2, attempt - 1));
        if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
      }
      if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
      try {
        if (task.params.intent === null) task.hostCreateAttempted = true;
        const result = await this.invoke(
          task, DlChannels.MAKER_CREATE_SESSION, [task.params.createOptions]);
        if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
        if (result === undefined || result === null || typeof result !== 'object'
          || Array.isArray(result)) throw new Error('新任务创建失败');
        const record = result as Record<string, Object>;
        if (readStr(record, 'sessionId') !== task.sessionId) {
          throw new Error('电脑没有采用本次任务编号，已停止发送首条消息');
        }
        return record;
      } catch (error) {
        const normalized = error instanceof Error ? error : new Error(safeErrorMessage(error));
        lastError = normalized;
        if (task.params.intent !== null) throw normalized;
        if ((task.params.legacyPlanRestore.length === 0 && !this.creationReady(task))
          || !isTransientNewSessionError(normalized)) throw normalized;
      }
    }
    try {
      const existing = await this.probeCreatedSession(task);
      if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
      return existing;
    } catch (e) {
      if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
      // 最终 probe 仍不确定时保留同 id 进入用户重试面。
    }
    throw lastError;
  }

  private async probeCreatedSession(
    task: NewSessionCreationTask,
  ): Promise<Record<string, Object>> {
    const result = await this.invoke(task, DlChannels.SESSIONS_GET, [task.sessionId]);
    if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
    const exact = exactNewSessionRecord(result, task.sessionId);
    if (exact === undefined) throw new Error('电脑返回了不匹配的任务信息');
    return exact;
  }

  private async probeCreatedSessionForRecovery(
    task: NewSessionCreationTask,
  ): Promise<NewSessionExactProbeResult> {
    const outcome = new NewSessionExactProbeResult();
    try {
      outcome.session = await this.probeCreatedSession(task);
      outcome.status = 'found';
    } catch (error) {
      if (this.isNotFoundError(error)) outcome.status = 'missing';
    }
    return outcome;
  }

  private async adoptCreatedSession(
    task: NewSessionCreationTask,
    createResult: Record<string, Object>,
    authoritativeHint: Record<string, Object> | undefined = undefined,
  ): Promise<void> {
    let authoritative = authoritativeHint;
    if (authoritative === undefined) {
      try {
        authoritative = await this.probeCreatedSession(task);
      } catch (e) {
        // create 回包足以继续；权威行稍后由 sessions push / 列表快照覆盖。
      }
    }
    if (!this.isCurrent(task)) return;
    if (authoritative !== undefined) {
      const session = parseSession(authoritative);
      session.pendingLocalCreation = true;
      task.session = session;
    } else {
      const workDir = readStr(createResult, 'workDir') || readStr(createResult, 'workingDir');
      if (workDir.length > 0) task.session.workingDir = workDir;
      task.session.pendingLocalCreation = true;
    }
    this.tasksStore?.upsertSession(task.deviceId, task.session);
  }

  private async probeFirstMessageDelivery(task: NewSessionCreationTask): Promise<string> {
    let confirmedMissing = 0;
    for (let i = 0; i < ENQUEUE_PROBE_DELAYS_MS.length; i++) {
      await creationDelay(ENQUEUE_PROBE_DELAYS_MS[i]);
      if (!this.isCurrent(task)) return 'unknown';
      if (this.messages?.hasMessageClientId(
        task.sessionId, task.firstMessageClientId, task.deviceId)) {
        return 'applied';
      }
      const projectionLoaded = await this.inputQueue?.refresh(task.deviceId, task.sessionId) ?? false;
      if (!this.isCurrent(task)) return 'unknown';
      if (!projectionLoaded) continue;
      if (this.durableRecord(task)?.firstAccepted === true) return 'queued';
      const projection = this.inputQueue?.getProjection(task.sessionId, task.deviceId);
      if (projection !== undefined && projection.pendingQueue.some((item) =>
        item.clientId === task.firstMessageClientId)) return 'queued';
      const messageVerdict = await this.messages?.probeMessageClientId(
        task.deviceId, task.sessionId, task.firstMessageClientId, 200) ?? 'unknown';
      if (!this.isCurrent(task)) return 'unknown';
      if (messageVerdict === 'applied') return 'applied';
      if (messageVerdict === 'missing') {
        confirmedMissing += 1;
        if (confirmedMissing >= 2) return 'missing';
      }
    }
    return 'unknown';
  }

  private async failEnqueue(task: NewSessionCreationTask, message: string): Promise<void> {
    if (!this.isCurrent(task)) return;
    this.cancelStart(task);
    this.foldDeferredIntoTask(task);
    task.status = 'enqueue-failed';
    task.failureKind = 'enqueue';
    task.error = message;
    task.session.pendingLocalCreation = false;
    this.inputQueue?.discardProjection(task.sessionId, task.deviceId);
    this.tasksStore?.setPendingLocalCreation(task.deviceId, task.sessionId, false);
    task.temporaryTopicHandedOff = true;
    this.notify();
    this.finishTemporaryTopicHandoff(task);
  }

  setForeground(foreground: boolean): void {
    if (this.foreground === foreground) return;
    this.foreground = foreground;
    this.temporaryTopics.forEach((task: NewSessionCreationTask): void => {
      const open = this.messages?.isSessionOpen(task.sessionId, task.deviceId);
      if (foreground) {
        if (!open && !task.temporaryTopicHandedOff) this.subscribeTemporaryTopic(task);
      } else if (task.temporaryTopicRequested) {
        task.temporaryTopicRequested = false;
        if (!open) this.queueTopicRemoval(task.deviceId, sessionTopic(task.sessionId));
      }
    });
  }

  private subscribeTemporaryTopic(task: NewSessionCreationTask): void {
    const client = this.client;
    if (client === undefined || task.temporaryTopicRequested) return;
    this.temporaryTopics.add(task);
    if (!this.foreground) return;
    const topic = sessionTopic(task.sessionId);
    // 同 id 重试先撤销上一轮未发出的补偿清理；已经发出的 unsubscribe 位于本次
    // subscribe 之前，同一连接上的最终状态仍以这次 subscribe 为准。
    this.cancelQueuedTopicRemoval(task.deviceId, topic);
    // 先记 lease，再发 RPC；clearAll 与 ACK 丢失窗口都能据此安排补偿 unsubscribe。
    task.temporaryTopicRequested = true;
    void client.subscribe(task.deviceId, [topic], TEMPORARY_TOPIC_TIMEOUT_MS).then(() => {
      if (!this.isCurrentLifecycle(task)) return;
      if (!this.foreground) {
        this.queueTopicRemoval(task.deviceId, topic);
        return;
      }
      if (task.temporaryTopicHandedOff) {
        return;
      }
      if (this.isCurrent(task) && this.temporaryTopics.has(task)) {
        return;
      } else {
        this.queueTopicRemoval(task.deviceId, topic);
      }
    }).catch(() => {
      if (!this.isCurrentLifecycle(task)) return;
      // 请求可能已在 Desktop 生效但 ACK 丢失；释放过的 lease 必须保留补偿清理。
      if (!task.temporaryTopicHandedOff
        && (!this.temporaryTopics.has(task) || !this.isCurrent(task))) {
        this.queueTopicRemoval(task.deviceId, topic);
      }
    });
  }

  private releaseTemporaryTopic(task: NewSessionCreationTask): void {
    this.temporaryTopics.delete(task);
    if (!this.isCurrentLifecycle(task)) return;
    if (task.temporaryTopicHandedOff) return;
    if (!task.temporaryTopicRequested) return;
    task.temporaryTopicRequested = false;
    this.queueTopicRemoval(task.deviceId, sessionTopic(task.sessionId));
  }

  /** notify 后让仍在场的 TaskPage 先登记正式订阅；页面已离场时才补做退订。 */
  private finishTemporaryTopicHandoff(task: NewSessionCreationTask): void {
    const lifecycleGeneration = task.lifecycleGeneration;
    setTimeout(() => {
      if (lifecycleGeneration !== this.lifecycleGeneration) return;
      this.temporaryTopics.delete(task);
      if (this.messages?.isSessionOpen(task.sessionId, task.deviceId)) {
        task.temporaryTopicRequested = false;
        return;
      }
      task.temporaryTopicHandedOff = false;
      this.releaseTemporaryTopic(task);
    }, TEMPORARY_TOPIC_HANDOFF_GRACE_MS);
  }

  private queueTopicRemoval(deviceId: string, topic: string): void {
    const key = `${deviceId}:${topic}`;
    this.topicRemovalEpochs.set(key, ++this.nextTopicRemovalEpoch);
    const topics = this.pendingTopicRemovals.get(deviceId) ?? new Set<string>();
    topics.add(topic);
    this.pendingTopicRemovals.set(deviceId, topics);
    this.flushTopicRemovals(deviceId);
  }

  private cancelQueuedTopicRemoval(deviceId: string, topic: string): void {
    const key = `${deviceId}:${topic}`;
    const topics = this.pendingTopicRemovals.get(deviceId);
    const hasPending = topics?.has(topic) === true;
    const hasInFlight = this.topicRemovalInFlight.has(key);
    if (!hasPending && !hasInFlight) {
      // 常规新任务没有旧 lease 需要失效，不为每个 session 永久保留空 epoch。
      this.topicRemovalEpochs.delete(key);
      return;
    }
    // 即使旧 unsubscribe 已在途也推进代次；它的完成回调不能消费之后的新 removal。
    this.topicRemovalEpochs.set(key, ++this.nextTopicRemovalEpoch);
    if (topics === undefined) return;
    topics.delete(topic);
    if (topics.size === 0) this.pendingTopicRemovals.delete(deviceId);
    if (!hasInFlight) this.topicRemovalEpochs.delete(key);
  }

  private flushTopicRemovals(deviceId: string): void {
    const client = this.client;
    const topics = this.pendingTopicRemovals.get(deviceId);
    if (client === undefined || client.getStatus() !== 'online'
      || topics === undefined || topics.size === 0) return;
    if (this.foreground) {
      topics.forEach((topic: string): void => {
        if (this.messages?.isSessionOpen(topic.slice(sessionTopic('').length), deviceId)) {
          this.cancelQueuedTopicRemoval(deviceId, topic);
        }
      });
      if (topics.size === 0) return;
    }
    const topic = Array.from(topics)[0];
    const key = `${deviceId}:${topic}`;
    if (this.topicRemovalInFlight.has(key)) return;
    const epoch = this.topicRemovalEpochs.get(key) ?? ++this.nextTopicRemovalEpoch;
    this.topicRemovalEpochs.set(key, epoch);
    this.topicRemovalInFlight.set(key, epoch);
    let waitForRetry = false;
    void client.unsubscribe(deviceId, [topic], TEMPORARY_TOPIC_TIMEOUT_MS).then(() => {
      if (this.topicRemovalEpochs.get(key) === epoch) {
        const current = this.pendingTopicRemovals.get(deviceId);
        current?.delete(topic);
        if (current !== undefined && current.size === 0) this.pendingTopicRemovals.delete(deviceId);
      }
    }).catch(() => {
      if (this.topicRemovalEpochs.get(key) === epoch) {
        waitForRetry = true;
        this.scheduleTopicRemovalRetry(deviceId);
      }
    }).finally(() => {
      if (this.topicRemovalInFlight.get(key) === epoch) {
        this.topicRemovalInFlight.delete(key);
      }
      const current = this.pendingTopicRemovals.get(deviceId);
      if (!this.topicRemovalInFlight.has(key) && current?.has(topic) !== true) {
        this.topicRemovalEpochs.delete(key);
      }
      if (!waitForRetry) this.flushTopicRemovals(deviceId);
    });
  }

  private scheduleTopicRemovalRetry(deviceId: string): void {
    if (this.topicRemovalRetryTimers.has(deviceId)) return;
    const timer = setTimeout(() => {
      this.topicRemovalRetryTimers.delete(deviceId);
      this.flushTopicRemovals(deviceId);
    }, TEMPORARY_TOPIC_RETRY_MS);
    this.topicRemovalRetryTimers.set(deviceId, timer);
  }

  /** 首条失败或返回编辑时，后续 outbox 与首条按发送顺序合并为一份可重发草稿。 */
  private foldDeferredIntoTask(task: NewSessionCreationTask): void {
    const followUps: QueuedInputItem[] = this.inputQueue?.takeDeferred(task.sessionId) ?? [];
    if (followUps.length === 0) return;
    const texts: string[] = [];
    if (task.firstMessageText.length > 0) texts.push(task.firstMessageText);
    for (let i = 0; i < followUps.length; i++) {
      if (followUps[i].text.length > 0) texts.push(followUps[i].text);
      task.firstMessageImages = task.firstMessageImages.concat(followUps[i].images);
      task.firstMessageFiles = task.firstMessageFiles.concat(followUps[i].files);
    }
    task.firstMessageText = texts.join('\n\n');
  }

  private isNotFoundError(error: Object): boolean {
    if (error instanceof DlError && error.code === 'NOT_FOUND') return true;
    const message = safeErrorMessage(error);
    return message.indexOf('[NOT_FOUND]') >= 0;
  }

  private async invoke(
    task: NewSessionCreationTask,
    channel: string,
    args: Object[],
    timeoutMs?: number,
  ): Promise<Object | undefined> {
    if (this.client === undefined) throw new Error('Device Link 未连接');
    if (this.linkOpener !== undefined) await this.linkOpener(task.deviceId);
    if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    options.timeoutMs = timeoutMs;
    options.preSend = (): void => {
      if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
      if ((channel === DlChannels.MAKER_CREATE_SESSION || channel === DlChannels.CREATE_AND_ENQUEUE) && task.params.intent !== null) {
        task.hostCreateAttempted = true;
        task.params.intent.createAttempted = true;
        task.params.intent.atomicAttempted = channel === DlChannels.CREATE_AND_ENQUEUE;
        this.checkpoint(task);
      }
    };
    const envelope = await this.client.invoke(task.deviceId, options);
    if (!this.isCurrent(task)) throw new Error('新任务创建已取消');
    return unwrapInvokeResult(envelope);
  }
}
