import { taskReadFailure } from '../tasks/TaskReadState';
import { CompanionTopic } from '../tasks/CompanionTopic';
import { applyInputLanguage } from './InputLanguage';
import { isRestoredQuestionAlreadyAnswered, projectionContainsInput, queuedModelUnavailable } from './portable/taskPresentation';
import { requiresAgentErrorConfigurationChange } from './SessionTailPresentation';
import { taskMoveReadOnly } from '../tasks/TaskModels';
import { invokePhysicalPeerId } from '../device-link/InvokeScheduler';
import { RemoteReadRetries } from './RemoteReadRetries';
import { CreationAttachmentFiles } from '../attachments/CreationAttachmentFiles';
import { NewSessionAttachments, NewSessionAttachmentAccess } from '../attachments/NewSessionAttachments';
import { common } from '@kit.AbilityKit';
import { InputOutboxFilePort, PersistedInput, PersistentInputOutbox } from './PersistentInputOutbox';
/**
 * Harmony 输入队列。
 *
 * 权威状态来自 Desktop `maker:input:get-projection` 与
 * `maker:input:projection` push；页面只消费归一化投影。所有操作复用 Mobile
 * 已使用的 `maker:input:*` 通道，不创建 Harmony 专用协议。
 */
import { fastModeWireValue } from '../tasks/ModelSpeed';
import { DlClient, DlError, DlInvokeOptions, isSafeUnsentDlError } from '../device-link/DlClient';
import { RemoteImageRef, RemoteSerializedAttachment } from '../attachments/AttachmentModels';
import { RemoteMessage, RemoteSession, readBool, readObj, readStr, recordOrEmpty, safeErrorMessage } from '../tasks/TaskModels';
import { liveActivityKey, unwrapInvokeResult } from '../tasks/TaskStore';
import { cancelSessionStart, isInputHeldByHost, trackSessionStart } from '../tasks/homeActions';
import { buildPersistedUserContent } from './MessageStore';
import { extractMobileSessionReferences, prepareMobileQueuedSessionReferences,
  prepareMobileQueuedSessionReferencesForSteer, SessionDeviceLookup } from './portable/sessionReferences';
import { ComposerFile } from '../attachments/ComposerFileQueue';
import { ComposerImage } from '../../components/ConversationComposer';
import { ComposerDocument, SerializedComposerDocument } from './ComposerDocument';
import { forwardedRequestDisplayText } from './MessageSourcePresentation';
import {
  UsageLimitWait, UsageLimitWaitState, readUsageLimitWait,
  shouldShowUsageLimitWait, usageLimitWaitCancelUnsupported,
} from './UsageLimitWait';
import {
  InputDeliveryReceipt, InputDeliveryState, boundedDeliveryClientIds, inputDeliveryResendAllowed,
  inputDeliveryStateRank, parseInputDeliveryProjection,
} from './InputDeliveryProjection';

const SETTLING_WINDOW_MS = 10000;
const REMOTE_EVIDENCE_LIMIT = 256;

export class QueuedInputItem {
  clientId: string = '';
  text: string = '';
  persistedContent: string = '';
  createdAt: string = '';
  raw: Record<string, Object> = {};
  images: RemoteImageRef[] = [];
  files: RemoteSerializedAttachment[] = [];
}

/** 自动化、其他任务或插件代发的排队条目（对齐 maker-shared isAutoSentQueueItem）。 */
function queuedInputIsAutoSent(item: QueuedInputItem): boolean {
  const kind = readStr(readObj(item.raw, 'origin'), 'kind');
  if (kind === 'scheduler' || kind === 'session') return true;
  return readStr(readObj(item.raw, 'sourcePlugin'), 'pluginId').trim().length > 0;
}

/**
 * 排队条目给人看的正文（对齐 maker-shared queueItemVisibleText）：自动代发的条目 `text` 是发给 Agent 的原文，
 * 显示落库内容；带附件时取 `{text}` 信封里的正文，并把粘贴段替换回折叠占位。
 * 落库内容是投影必填字段，有意为空时照样显示为空。
 */
export function queuedInputDisplayText(item: QueuedInputItem): string {
  if (!queuedInputIsAutoSent(item)) return item.text;
  const persisted = item.persistedContent;
  const rangesRaw = readObj(item.raw, 'chatMessage')['pastedTextRanges'];
  const ranges = Array.isArray(rangesRaw) ? rangesRaw as Object[] : [];
  const files = item.raw['files'];
  if ((!Array.isArray(files) || files.length === 0) && ranges.length === 0) {
    return forwardedRequestDisplayText(persisted);
  }
  let envelopeText: string | null = null;
  try {
    const content = JSON.parse(persisted) as Object;
    if (content !== null && typeof content === 'object' && !Array.isArray(content)) {
      const text = (content as Record<string, Object>)['text'];
      if (typeof text === 'string') envelopeText = text as string;
    }
  } catch (_error) {
    // 不是信封：落库内容本身就是可见正文。
  }
  if (envelopeText === null) return forwardedRequestDisplayText(persisted);
  return forwardedRequestDisplayText(replacePastedRanges(envelopeText, ranges));
}

/** 区间不合法时整体放弃替换，退回信封正文。 */
function replacePastedRanges(text: string, ranges: Object[]): string {
  if (ranges.length === 0) return text;
  let cursor = 0;
  const parts: string[] = [];
  for (let i = 0; i < ranges.length; i++) {
    const item = ranges[i];
    if (item === null || typeof item !== 'object' || Array.isArray(item)) return text;
    const range = item as Record<string, Object>;
    const start = range['start'];
    const end = range['end'];
    const display = range['display'];
    if (typeof start !== 'number' || typeof end !== 'number' || !Number.isInteger(start) || !Number.isInteger(end)
      || (start as number) < cursor || (end as number) <= (start as number) || (end as number) > text.length
      || typeof display !== 'string') return text;
    parts.push(text.slice(cursor, start as number), display as string);
    cursor = end as number;
  }
  parts.push(text.slice(cursor));
  return parts.join('');
}

export class UnsentInput {
  item: QueuedInputItem = new QueuedInputItem();
  generation: string = '';
  receivedAt: number = 0;
}

class InputQueueResumeOptions {
  resumeExecution: boolean = true;
}

export type PendingInputDeleteEffect = 'local' | 'host';
export type PendingInputDeleteResult = 'submitted' | 'changed' | 'unavailable';

export class PendingInputDeleteIntent {
  deviceId: string = '';
  sessionId: string = '';
  clientId: string = '';
  effect: PendingInputDeleteEffect = 'host';
  scopeGeneration: number = 0;
}

export class InputProjectionState {
  restoredQuestionClientIds?: string[];
  restoredQuestionBatch: string = '';
  unsentInputs: UnsentInput[] = [];
  sessionId: string = '';
  legacyMisses: Set<string> = new Set();
  heldByHost: boolean = false;
  pendingQueue: QueuedInputItem[] = [];
  steeringQueueClientIds: string[] = [];
  withdrawnQueueClientIds: string[] = [];
  queueHoldPerMessage: boolean = false;
  queuePaused: boolean = false;
  queueExpanded: boolean = false;
  queueInteractionLocks: string[] = [];
  queueEditLocks: string[] = [];
  queueAbortPending: boolean = false;
  error: string = '';
  errorRetryText: string = '';
  errorCanContinue: boolean = false;
  recoveryClientId: string = '';
  clearBoundaryMs?: number | null;
  tailRecoveryTarget: string = '';
  tailRecoveryId: string = '';
  tailRecoveryAction: string = '';
  queuedModelUnavailable: boolean = false;
  workdirBlockedId: string = '';
  piRestoreTimeoutQueued: boolean = false;
  actionMessages: Record<string, Object> = {};
  errorReason: string = '';
  toolLoop?: Object;
  errorInstanceId: string = '';
  errorPersistId: string = '';
  networkRecoveryWaiting: string = '';
  credentialSwitchWaiting: boolean = false;
  credentialSwitchBlockedBy: string[] = [];
  autoResumePending: Record<string, Object> | undefined = undefined;
  continuationTurnClientId: string = '';
  continuationInFlightProjectionCapability: string = 'unknown';
  usageLimitWait: UsageLimitWait | undefined = undefined;
  inputDeliveryVersion: number | undefined = undefined;
  deliveryReceipts: InputDeliveryReceipt[] = [];

  get hostCanContinueAfterError(): boolean {
    return this.tailRecoveryId ? this.tailRecoveryAction === 'continue' : this.errorCanContinue;
  }

  get canContinueAfterError(): boolean {
    return this.error.length > 0 && this.errorRetryText.length === 0 && this.hostCanContinueAfterError
      && !requiresAgentErrorConfigurationChange(this.error);
  }
}

export function allHeldCount(projection: InputProjectionState): number {
  if (!projection.queueHoldPerMessage || isQueueEffectivelyPaused(projection) || projection.queueAbortPending) return 0;
  const visible = projection.pendingQueue.filter((item: QueuedInputItem): boolean =>
    !item.clientId.startsWith('question-reply:answered:') && !item.clientId.startsWith('remote-exec-bg:'));
  return visible.every((item: QueuedInputItem): boolean => item.raw['held'] === true) ? visible.length : 0;
}

export function shouldShowQueuePauseBanner(projection: InputProjectionState): boolean {
  const hasVisibleItems = projection.pendingQueue.some((item: QueuedInputItem): boolean =>
    !item.clientId.startsWith('question-reply:answered:') && !item.clientId.startsWith('remote-exec-bg:'));
  return (projection.queuePaused && (projection.pendingQueue.length === 0 || hasVisibleItems))
    || (isExecutionPaused(projection) && hasVisibleItems);
}

export function isExecutionPaused(projection: InputProjectionState): boolean {
  return projection.queueInteractionLocks.includes('execution-pause');
}

export function isQueueEffectivelyPaused(projection: InputProjectionState): boolean {
  return projection.queuePaused || isExecutionPaused(projection);
}

export function hasBlockingQueueInteractionLock(projection: InputProjectionState): boolean {
  return projection.queueInteractionLocks.some((lock: string): boolean => lock !== 'execution-pause');
}

class SettlingAnchor {
  before: string = '';
  after: Set<string> = new Set();
}

function settlingIdentity(row: RemoteMessage): string {
  if (row.toolUseId) return row.role + ':' + row.toolUseId;
  return row.clientId || row.id;
}

class LocalInputDelivery {
  order: number = 0;
  deviceId: string = '';
  clientId: string = '';
  versionKnown: boolean = false;
  state: InputDeliveryState = 'unknown';
  locallyProvenUnsent: boolean = true;
  cancelled: boolean = false;
  historyConfirmed: boolean = false;
  hostObserved: boolean = false;
  /**
   * 新版电脑在没有任何投递在途时、对本条明确回了 unknown：它先等队列落盘再查快照与历史，
   * 并按 clientId 对远程入队去重，所以可用原 clientId 重新投递。新一轮投递开始即作废。
   */
  hostConfirmedAbsent: boolean = false;
  absenceConnection: string = '';
  autoRetryUntil: number = 0;
  connectionRecovery: string = '';
  durableSendAttempt: boolean = false;
  attemptToken: number = 0;
  sendingAttempts: number = 0;
  activeReferences: number = 0;
}

class UsageLimitWaitCancellation {
  deviceId: string = '';
  connectionScope: string = '';
  dispatchEpoch: number = 0;
  authorityEpoch: number = 0;
  resumeAt: number = 0;
  cancelling: boolean = true;
  error: string = '';
}

class ActiveInputTarget {
  deviceId: string = '';
  owners: Set<string> = new Set();
}

class DeferredDispatchTarget {
  deviceId: string = '';
  session: RemoteSession = new RemoteSession();
}

class ConnectionDispatchTarget {
  deviceId: string = '';
  session?: RemoteSession;
}

class TopicRetry {
  clientId: string = '';
  attempts: number = 0;
  timer: number = -1;
}

class TopicValidationFailure extends Error {
  retryable: boolean;
  constructor(error: Object) {
    super(safeErrorMessage(error));
    this.retryable = taskReadFailure(error) === 'replay';
  }
}

function topicSendInterrupted(error: Object): boolean {
  return error instanceof TopicValidationFailure || isSafeUnsentDlError(error)
    || (error instanceof DlError && error.code === 'CANCELLED' && !error.inFlight);
}

/** One stable client ID stays sending on both initial dispatch and retry. */
export function pendingInputPhase(failed: boolean, sending: boolean, editing: boolean, paused: boolean): string {
  if (failed) return 'failed';
  if (sending) return 'sending';
  if (editing) return 'editing';
  return paused ? 'paused' : 'queued';
}

export const LOCAL_SEND_STATUS_DELAY_MS = 600;
const LOCAL_SENDS_REMEMBERED = 50;

export class PendingQueueBubble {
  unsentGeneration: string = '';
  clientId: string = '';
  text: string = '';
  phase: string = 'queued';
  queueIndex: number = 0;
  hold: string = '';
  errorText: string = '';
  deliveryState: InputDeliveryState = 'unknown';
  deliveryRetryAllowed: boolean = true;
  workdirMissing: boolean = false;
  deliveryCheckAndRetry: boolean = false;
  deliveryUnconfirmed: boolean = false;
  images: RemoteImageRef[] = [];
  files: RemoteSerializedAttachment[] = [];
}

/**
 * ArkUI 的 ForEach 会按 key 复用节点；队列气泡的 clientId 在整个发送生命周期不变，
 * 因此 key 还必须包含会改变展示的投影字段，才能让“发送中 → 排队中”和出队后的
 * 序号递补立即重建对应行。
 */
export function pendingQueueBubbleRenderKey(item: PendingQueueBubble): string {
  let contentHash = 0;
  const content = `${item.text}\n${item.errorText}`;
  for (let i = 0; i < content.length; i++) {
    contentHash = ((contentHash * 31) + content.charCodeAt(i)) >>> 0;
  }
  return `message-${item.clientId}-${item.phase}-${item.queueIndex}-${contentHash}`
    + `-${item.images.length}-${item.files.length}-${item.deliveryState}-${item.deliveryRetryAllowed}-${item.deliveryCheckAndRetry}-${item.deliveryUnconfirmed}-${item.unsentGeneration}-${item.hold}-${item.workdirMissing}`;
}

function readStringArray(value: Object | undefined): string[] {
  const out: string[] = [];
  if (!Array.isArray(value)) return out;
  const list = value as Object[];
  for (let i = 0; i < list.length; i++) {
    if (typeof list[i] === 'string') out.push(list[i] as string);
  }
  return out;
}

/** 与 Mobile 的产品 turn 终态判定同源；provider continuation 边界不算终态。 */
export function isTerminalMakerInputEvent(event: Object | undefined): boolean {
  if (event === undefined || event === null || typeof event !== 'object' || Array.isArray(event)) {
    return false;
  }
  const record = event as Record<string, Object>;
  const continuation = record['turnContinuationId'];
  const hasContinuation = typeof continuation === 'number'
    && Number.isSafeInteger(continuation) && continuation >= 0;
  if (hasContinuation) return false;
  const type = readStr(record, 'type');
  if (type === 'done') return true;
  if (type === 'error') {
    const data = readObj(record, 'data');
    return readBool(data, 'isTerminal', !readBool(data, 'willRetry', false));
  }
  if (type === 'status') {
    const data = readObj(record, 'data');
    return data['isRunning'] === false;
  }
  return false;
}

function parseImages(value: Object | undefined): RemoteImageRef[] {
  const out: RemoteImageRef[] = [];
  if (!Array.isArray(value)) return out;
  const rows = value as Object[];
  for (let i = 0; i < rows.length; i++) {
    const raw = rows[i];
    if (raw === undefined || raw === null || typeof raw !== 'object' || Array.isArray(raw)) continue;
    const record = raw as Record<string, Object>;
    const image = new RemoteImageRef();
    image.url = readStr(record, 'url');
    if (image.url.length === 0) image.url = readStr(record, 'path');
    image.originalName = readStr(record, 'originalName');
    if (image.originalName.length === 0) image.originalName = readStr(record, 'name');
    image.mimeType = readStr(record, 'mimeType');
    const size = record['size'];
    image.size = typeof size === 'number' ? size : 0;
    image.sha256 = readStr(record, 'sha256');
    image.base64 = readStr(record, 'base64');
    if (image.url.length > 0 || image.base64.length > 0) out.push(image);
  }
  return out;
}

function parseAttachments(value: Object | undefined): RemoteSerializedAttachment[] {
  const out: RemoteSerializedAttachment[] = [];
  if (!Array.isArray(value)) return out;
  const rows = value as Object[];
  for (let i = 0; i < rows.length; i++) {
    const raw = rows[i];
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) continue;
    const row = raw as Record<string, Object>;
    const item = new RemoteSerializedAttachment();
    item.id = readStr(row, 'id'); item.name = readStr(row, 'name'); item.path = readStr(row, 'path');
    item.ext = readStr(row, 'ext'); item.sha256 = readStr(row, 'sha256');
    item.category = readStr(row, 'category'); item.mimeType = readStr(row, 'mimeType');
    item.url = readStr(row, 'url'); item.originalName = readStr(row, 'originalName');
    const size = row['size']; item.size = typeof size === 'number' ? size : 0;
    if (item.path.length > 0 && item.category !== 'image') out.push(item);
  }
  return out;
}

export function parseQueuedInputItem(raw: Record<string, Object>): QueuedInputItem | null {
  const sanitized: Record<string, Object> = {};
  const keys = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    if (keys[i] === 'trustedSessionReferenceContexts'
      || keys[i] === 'sessionReferencesRequireTrustedSnapshot') continue;
    sanitized[keys[i]] = raw[keys[i]];
  }
  const item = new QueuedInputItem();
  item.clientId = readStr(sanitized, 'clientId');
  item.text = readStr(sanitized, 'text');
  item.persistedContent = readStr(sanitized, 'persistedContent');
  item.raw = sanitized;
  const chat = readObj(sanitized, 'chatMessage');
  item.createdAt = readStr(chat, 'createdAt');
  item.images = parseImages(chat['images']);
  item.files = parseAttachments(sanitized['files']);
  if (item.clientId.length === 0
    || typeof sanitized['text'] !== 'string'
    || typeof sanitized['persistedContent'] !== 'string'
    || typeof sanitized['model'] !== 'string'
    || typeof sanitized['workingDir'] !== 'string'
    || sanitized['createOpts'] === null
    || typeof sanitized['createOpts'] !== 'object'
    || Array.isArray(sanitized['createOpts'])
    || readStr(chat, 'role') !== 'user') return null;
  return item;
}

export function parseInputProjection(
  value: Object | undefined,
  fallbackSessionId: string,
): InputProjectionState {
  const state = new InputProjectionState();
  state.sessionId = fallbackSessionId;
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return state;
  }
  const raw = value as Record<string, Object>;
  if (Array.isArray(raw['restoredQuestionClientIds'])) {
    state.restoredQuestionClientIds = readStringArray(raw['restoredQuestionClientIds']).slice(0, 50);
    state.restoredQuestionBatch = readStr(raw, 'restoredQuestionBatch');
  }
  state.heldByHost = isInputHeldByHost(raw);
  const boundary = raw['clearBoundaryMs'];
  if (boundary === null || (typeof boundary === 'number' && Number.isFinite(boundary) && boundary >= 0)) {
    state.clearBoundaryMs = boundary === null ? null : Math.floor(boundary as number);
  }
  const delivery = parseInputDeliveryProjection(value);
  state.inputDeliveryVersion = delivery.inputDeliveryVersion;
  state.deliveryReceipts = delivery.deliveryReceipts;
  state.continuationInFlightProjectionCapability = Object.keys(raw)
    .includes('continuationTurnClientId') ? 'supported' : 'legacy';
  const sessionId = readStr(raw, 'sessionId');
  if (sessionId.length > 0) state.sessionId = sessionId;
  const queue = raw['pendingQueue'];
  if (Array.isArray(queue)) {
    const rows = queue as Object[];
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      if (row === undefined || row === null || typeof row !== 'object' || Array.isArray(row)) continue;
      const item = parseQueuedInputItem(row as Record<string, Object>);
      if (item !== null) state.pendingQueue.push(item);
    }
  }
  const unsent = raw['unsentInputs'];
  if (Array.isArray(unsent)) {
    for (const value of unsent as Object[]) {
      const entry = recordOrEmpty(value);
      const generation = readStr(entry, 'generation');
      const item = parseQueuedInputItem(recordOrEmpty(entry['item']));
      if (!generation.trim() || generation.length > 64 || item === null || item.clientId.length > 256
        || !item.clientId.trim() || state.unsentInputs.some((row: UnsentInput): boolean => row.item.clientId === item.clientId)) continue;
      const row = new UnsentInput();
      row.item = item;
      row.generation = generation;
      row.receivedAt = typeof entry['receivedAt'] === 'number' && Number.isFinite(entry['receivedAt'] as number) ? entry['receivedAt'] as number : 0;
      state.unsentInputs.push(row);
      if (state.unsentInputs.length === 4) break;
    }
  }
  state.withdrawnQueueClientIds = readStringArray(raw['withdrawnQueueClientIds']);
  state.steeringQueueClientIds = readStringArray(raw['steeringQueueClientIds']);
  state.queueHoldPerMessage = raw['queueHoldPerMessage'] === true;
  state.queuePaused = readBool(raw, 'queuePaused', false);
  state.queueExpanded = readBool(raw, 'queueExpanded', false);
  state.queueInteractionLocks = readStringArray(raw['queueInteractionLocks']);
  state.queueEditLocks = readStringArray(raw['queueEditLocks']);
  state.queueAbortPending = readBool(raw, 'queueAbortPending', false);
  state.error = readStr(raw, 'error');
  state.errorReason = readStr(raw, 'errorReason');
  state.toolLoop = raw['toolLoop'];
  if (state.error.includes('current Pi catalog')) state.queuedModelUnavailable = queuedModelUnavailable(state.error, raw);
  if (state.errorReason === 'acp-action-required') state.actionMessages = readObj(readObj(raw, 'actionRequired'), 'userMessages');
  state.errorInstanceId = readStr(raw, 'errorInstanceId');
  state.errorPersistId = readStr(raw, 'errorPersistId');
  state.errorRetryText = readStr(raw, 'errorRetryText');
  state.errorCanContinue = readBool(raw, 'errorCanContinue', false);
  const tailRecovery = readObj(raw, 'tailRecovery');
  const tailId = readStr(tailRecovery, 'id');
  const tailAction = readStr(tailRecovery, 'action');
  if (tailId.length > 0 && tailId.length <= 128 && tailId.trim() === tailId
    && (tailAction === 'continue' || tailAction === 'dismiss'
      || (tailAction === 'retry' && readStr(tailRecovery, 'targetClientId').length > 0))) {
    state.tailRecoveryTarget = readStr(tailRecovery, 'targetClientId');
    state.tailRecoveryId = tailId;
    state.tailRecoveryAction = tailAction;
  }
  const recovery = readObj(raw, 'recovery');
  if (recovery['kind'] === 'active-turn') state.recoveryClientId = readStr(readObj(recovery, 'item'), 'clientId').trim();
  else if (recovery['kind'] === 'queue-head') state.recoveryClientId = readStr(recovery, 'clientId').trim();
  const head = state.queueHoldPerMessage
    ? state.pendingQueue.find((item: QueuedInputItem): boolean => item.raw['held'] !== true) : state.pendingQueue[0];
  const headClientId = head?.clientId ?? '';
  if (state.error.startsWith('WORKDIR_MISSING: ') && recovery['kind'] === 'queue-head'
    && recovery['clientId'] === headClientId) state.workdirBlockedId = headClientId;
  state.piRestoreTimeoutQueued = headClientId.length > 0 && recovery['kind'] === 'queue-head'
    && recovery['clientId'] === headClientId
    && /^LAZY_CREATE_FAILED: pi rpc timeout after \d+ms: switch_session$/.test(state.error);
  state.usageLimitWait = readUsageLimitWait(raw['usageLimitWait']);
  const recoveryWait = readObj(raw, 'networkRecoveryWait');
  const expiresAt = recoveryWait['expiresAt'];
  if (typeof expiresAt === 'number' && Number.isFinite(expiresAt) && expiresAt > 0) {
    state.networkRecoveryWaiting = recoveryWait['reason'] === 'remote-device' ? 'remote-device' : 'network';
  }
  const autoResumePending = raw['autoResumePending'];
  if (autoResumePending !== undefined && autoResumePending !== null
    && typeof autoResumePending === 'object' && !Array.isArray(autoResumePending)) {
    state.autoResumePending = autoResumePending as Record<string, Object>;
  }
  state.continuationTurnClientId = readStr(raw, 'continuationTurnClientId');
  const rawCredentialWait = raw['credentialSwitchWait'];
  state.credentialSwitchWaiting = rawCredentialWait !== undefined && rawCredentialWait !== null
    && typeof rawCredentialWait === 'object' && !Array.isArray(rawCredentialWait);
  const credentialWait = readObj(raw, 'credentialSwitchWait');
  state.credentialSwitchBlockedBy = readStringArray(credentialWait['blockedBySessionIds']);
  return state;
}

export class QueueEditLease {
  editLockId: string;
  acknowledged: boolean = false;
  constructor(id: string) { this.editLockId = id; }
}

export class SuspendedQueueEdit {
  client: string = '';
  document: ComposerDocument = new ComposerDocument();
  images: ComposerImage[] = [];
  files: ComposerFile[] = [];
  borrowed: Set<string> = new Set();
  lease: QueueEditLease = new QueueEditLease('');
  ready: Promise<void> = Promise.resolve();
  attempted: boolean = false;
  voice: boolean = false;
}

class PendingUnlock {
  device: string;
  session: string;
  client: string;
  lease: QueueEditLease;
  generation: string = '';
  sending: boolean = false;
  retryRequested: boolean = false;

  constructor(device: string, session: string, client: string, lease: QueueEditLease) {
    this.device = device;
    this.session = session;
    this.client = client;
    this.lease = lease;
  }
}

export class InputQueueStore {
  suspendedEdits: Map<string, SuspendedQueueEdit> = new Map();
  private ownedEditLocks: Set<string> = new Set();
  private pendingUnlocks: Set<PendingUnlock> = new Set();
  private verifyTopic?: (device: string, topic: CompanionTopic) => Promise<void>;

  setTopicBinding(lookup: (device: string, session: string) => CompanionTopic | undefined,
    verify: (device: string, topic: CompanionTopic) => Promise<void>): void {
    this.persistentOutbox.topicFor = lookup;
    this.verifyTopic = verify;
  }

  private readonly persistentOutbox: PersistentInputOutbox;
  private readonly sharedPersistentOutbox: PersistentInputOutbox;

  constructor(files?: InputOutboxFilePort, filesDir?: string, readRetries: RemoteReadRetries = new RemoteReadRetries()) {
    this.readRetries = readRetries;
    this.persistentOutbox = new PersistentInputOutbox(files);
    this.sharedPersistentOutbox = new PersistentInputOutbox(files);
    if (files !== undefined && filesDir !== undefined) {
      this.persistentOutbox.initFilesDir(filesDir);
      this.sharedPersistentOutbox.initFilesDir(filesDir);
    }
  }
  private outbox(device: string): PersistentInputOutbox { return invokePhysicalPeerId(device) !== device ? this.sharedPersistentOutbox : this.persistentOutbox; }

  private uploadFiles?: CreationAttachmentFiles;
  private uploads: Map<string, NewSessionAttachments> = new Map();
  hasBackgroundSend(): boolean {
    if (this.preparingUploads.size || this.enqueueingClientIds.size || this.settlingExpiryTimers.size) return true;
    for (const rows of [this.connectionWaitingBySession, this.deferredBySession]) {
      for (const items of rows.values()) {
        if (items.some((item: QueuedInputItem): boolean => !this.failedByClientId.has(item.clientId))) return true;
      }
    }
    return false;
  }

  private preparingUploads: Set<string> = new Set();
  attachmentAccess: NewSessionAttachmentAccess = new NewSessionAttachmentAccess();

  initPersistence(context: common.Context): void {
    this.uploadFiles = new CreationAttachmentFiles(context);
    this.persistentOutbox.init(context); this.sharedPersistentOutbox.init(context);
  }

  private creationAccountId: string = '';

  setAccountScope(accountId: string, sharedAccountId: string = accountId): void {
    if (accountId !== this.creationAccountId) {
      this.suspendedEdits.clear();
      this.ownedEditLocks.clear();
      this.pendingUnlocks.clear();
      this.durableInputConnections.clear();
      this.topicRetries.forEach((retry: TopicRetry): void => clearTimeout(retry.timer));
      this.topicRetries.clear();
      this.finishedCreations.clear();
      this.uploads.forEach((batch: NewSessionAttachments): void => batch.cancel());
      this.uploads.clear();
      this.preparingUploads.clear();
    }
    this.creationAccountId = accountId;
    const restore = (device: string, session: string, client: string, id: string): void => {
      if (this.ownedEditLocks.has(id)) return;
      this.ownedEditLocks.add(id);
      this.pendingUnlocks.add(new PendingUnlock(device, session, client, new QueueEditLease(id)));
    };
    this.persistentOutbox.setAccountScope(accountId, (device: string, session: string, client: string, id: string): void => {
      if (invokePhysicalPeerId(device) === device) restore(device, session, client, id);
    });
    this.sharedPersistentOutbox.setAccountScope(sharedAccountId, (device: string, session: string, client: string, id: string): void => {
      if (invokePhysicalPeerId(device) !== device) restore(device, session, client, id);
    });
  }

  clearPersistent(): void {
    this.persistentOutbox.clear(); this.sharedPersistentOutbox.clear();
  }

  /** Allocate on the existing input-ID path before transferring an imported draft. */
  createDocumentClientId(): string { return this.nextClientId(); }

  private noteLocalSend(clientId: string): void {
    this.localSendStartedAt.delete(clientId);
    this.localSendStartedAt.set(clientId, Date.now());
    if (this.localSendStartedAt.size > LOCAL_SENDS_REMEMBERED) {
      this.localSendStartedAt.delete(this.localSendStartedAt.keys().next().value as string);
    }
  }

  localSendStatusDelay(clientId: string, now: number): number {
    const startedAt = this.localSendStartedAt.get(clientId);
    return startedAt === undefined ? 0 : Math.max(0, startedAt + LOCAL_SEND_STATUS_DELAY_MS - now);
  }

  refreshQueuedAtRunStart(deviceId: string, sessionId: string): void {
    if (this.activeTargets.get(sessionId)?.deviceId !== deviceId
      || this.getProjection(sessionId, deviceId).pendingQueue.length === 0) return;
    void this.refresh(deviceId, sessionId);
  }

  hasPersistedDocument(deviceId: string, sessionId: string, clientId: string): boolean {
    return this.outbox(deviceId).forSession(deviceId, sessionId).some((record): boolean =>
      record.item['clientId'] === clientId);
  }

  waitingForCloudHome(deviceId: string, sessionId: string): boolean {
    for (const record of this.outbox(deviceId).forSession(deviceId, sessionId)) {
      const id = readStr(record.item, 'clientId');
      const delivery = this.localDeliveries.get(sessionId)?.get(id);
      const state = this.getInputDeliveryState(sessionId, id, deviceId);
      if (record.firstAccepted || delivery?.hostObserved || delivery?.historyConfirmed || state === 'accepted' || state === 'removed') continue;
      if (delivery?.cancelled || this.failedByClientId.has(id) || record.item['held'] === true) return false;
      return this.enqueueingClientIds.has(id) || (delivery?.sendingAttempts ?? 0) > 0 ||
        (this.connectionWaitingBySession.get(sessionId) ?? []).some((item: QueuedInputItem): boolean => item.clientId === id);
    }
    return false;
  }

  private recoveredInputs(deviceId: string, sessionId: string): QueuedInputItem[] {
    const rows: QueuedInputItem[] = [];
    for (const record of this.outbox(deviceId).forSession(deviceId, sessionId)) {
      if (record.firstAccepted) continue;
      const item = parseQueuedInputItem(record.item);
      if (item === null) continue;
      this.ownInputDelivery(deviceId, sessionId, item.clientId);
      const delivery = this.localDeliveries.get(sessionId)?.get(item.clientId);
      // A live enqueue writes its recovery marker before awaiting link open. A UI read
      // must not reinterpret that marker as an ambiguous send and block the first dispatch.
      if (delivery !== undefined && !this.enqueueingClientIds.has(item.clientId)
        && delivery.sendingAttempts === 0 && !delivery.hostObserved) {
        delivery.versionKnown = true;
        delivery.connectionRecovery = record.connectionRecovery;
        delivery.locallyProvenUnsent = !record.sendStarted && !record.connectionRecovery;
      }
      rows.push(item);
    }
    return rows;
  }

  private removeOutboxIfHostOwns(deviceId: string, sessionId: string, projection: InputProjectionState): void {
    const owned = new Set<string>();
    for (const item of projection.pendingQueue) owned.add(item.clientId);
    for (const row of projection.unsentInputs) owned.add(row.item.clientId);
    for (const receipt of projection.deliveryReceipts) {
      if (receipt.state !== 'unknown') owned.add(receipt.clientId);
    }
    for (const item of this.outbox(deviceId).forSession(deviceId, sessionId)) {
      const clientId = readStr(item.item, 'clientId');
      if (!owned.has(clientId)) continue;
      const accepted = projection.pendingQueue.some((entry: QueuedInputItem): boolean => entry.clientId === clientId)
        || projection.deliveryReceipts.some((entry: InputDeliveryReceipt): boolean =>
          entry.clientId === clientId && entry.state === 'accepted');
      if (accepted) {
        try { this.outbox(deviceId).acceptCreationFirst(deviceId, sessionId, clientId); } catch (_) {}
      }
      this.outbox(deviceId).remove(deviceId, sessionId, clientId);
    }
    this.pruneFinishedCreation(deviceId, sessionId);
  }
  private readRetries: RemoteReadRetries;
  private client: DlClient | undefined = undefined;
  private linkOpener: ((deviceId: string) => Promise<void>) | undefined = undefined;
  private listeners: Array<() => void> = [];
  private hostQueues: Set<string> = new Set();
  private projections: Map<string, InputProjectionState> = new Map();
  private enqueueingClientIds: Set<string> = new Set();
  private localSendStartedAt: Map<string, number> = new Map();
  private failedByClientId: Map<string, string> = new Map();
  /** 已从权威队列派发、等待正式 messages:created 回流的条目。 */
  private settlingBySession: Map<string, QueuedInputItem[]> = new Map();
  scheduleSettlingRead: (callback: () => void, delay: number) => number = (callback: () => void, delay: number): number => setTimeout(callback, delay);
  refreshSettlingHistory?: (deviceId: string, sessionId: string) => Promise<boolean>;
  private settlingAnchors: Map<string, SettlingAnchor> = new Map();
  private settlingExpiryTimers: Map<string, number> = new Map();
  /** 新任务尚未完成 create + 首条 enqueue 时，本地承接后续消息的 FIFO outbox。 */
  private deferredBySession: Map<string, QueuedInputItem[]> = new Map();
  private deferredDispatchTargets: Map<string, DeferredDispatchTarget> = new Map();
  /**
   * pump 不能只用 sessionId 做一个布尔锁：旧页面清理后，同名任务可能很快重新
   * 建立新的 pump。用 token 保护 finally，避免旧 pump 把新 pump 的锁误删。
   */
  private deferredPumps: Map<string, number> = new Map();
  /** 删除当前派发项后，等旧 pump 释放锁再续发剩余 deferred 项。 */
  private deferredPumpRestartSessions: Set<string> = new Set();
  private topicRetries: Map<string, TopicRetry> = new Map();
  private connectionPumps: Map<string, number> = new Map();
  /** clear/device switch 后，旧 pump 即使完成 await 也不能继续消费新任务的数据。 */
  private dispatchEpochs: Map<string, number> = new Map();
  private nextDispatchEpoch: number = 0;
  private dispatchEpochFloor: number = 0;
  private nextPumpToken: number = 0;
  /** 已从 deferred 移入本地 projection、但尚未被 Desktop 确认接收的条目。 */
  private deferredDispatchClientIds: Set<string> = new Set();
  /** 能证明尚未发出的断线消息；恢复投影成功后才按 FIFO 自动续发。 */
  private connectionWaitingBySession: Map<string, QueuedInputItem[]> = new Map();
  private connectionDispatchTargets: Map<string, ConnectionDispatchTarget> = new Map();
  /** 用户主动删除的条目不能被队列 diff 误判为“派发中”。 */
  private locallyRemovedClientIds: Set<string> = new Set();
  /** 删除回包与补拉都失败时，等待下一份权威投影裁决是否真的删除。 */
  private uncertainRemovalClientIds: Set<string> = new Set();
  /** 每个任务的输入投影权威代次；晚到 RPC 结果只能在代次未变化时提交。 */
  private authorityEpochs: Map<string, number> = new Map();
  private nextAuthorityEpoch: number = 0;
  private authorityEpochFloor: number = 0;
  /**
   * Desktop 已经见过的输入 clientId 证据。正值表示仍出现在远端投影，负值表示
   * 已被正式消息/删除结果消费；仅本地乐观写入绝不进入此账本。
   */
  private remoteEvidenceEpochs: Map<string, number> = new Map();
  private remoteEvidenceBySession: Map<string, Map<string, number>> = new Map();
  private nextRemoteEvidenceEpoch: number = 0;
  private remoteEvidenceEpochFloor: number = 0;
  /** 当前页面真正打开的任务；重连后只补这些投影，避免全量重放。 */
  private activeTargets: Map<string, ActiveInputTarget> = new Map();
  /** 投影所属桌面设备；用于 presence 离线/移除时精准失权。 */
  private sessionDevices: Map<string, string> = new Map();
  /** 设备失权后，迟到的 projection push 不能重新夺回已清空的 session。 */
  private unavailableDevices: Set<string> = new Set();
  private pausedDevices: Set<string> = new Set();
  private connectionEditLeases: Map<string, QueueEditLease> = new Map();
  /** 同一任务的恢复拉取 single-flight；authority epoch 负责隔离清理后的旧结果。 */
  private refreshOperations: Map<string, Promise<boolean>> = new Map();
  private sendSequence: number = 0;
  private deliveryOrder: number = 0;
  private acceptedListeners: Array<(deviceId: string, sessionId: string, clientId: string) => void> = [];

  /** 电脑已接收一条用户输入（离线时是重连后才送达）。 */
  onInputAccepted(listener: (deviceId: string, sessionId: string, clientId: string) => void): () => void {
    this.acceptedListeners.push(listener);
    return (): void => {
      const index = this.acceptedListeners.indexOf(listener);
      if (index >= 0) this.acceptedListeners.splice(index, 1);
    };
  }

  private emitInputAccepted(deviceId: string, sessionId: string, clientId: string): void {
    if (!this.getProjection(sessionId, deviceId).unsentInputs.some((row: UnsentInput): boolean =>
      row.item.clientId === clientId)) this.outbox(deviceId).acceptCreationFirst(deviceId, sessionId, clientId);
    this.pruneFinishedCreation(deviceId, sessionId);
    for (const listener of this.acceptedListeners.slice()) listener(deviceId, sessionId, clientId);
  }
  private usageLimitScopeGeneration: number = 0;
  private usageLimitCancelUnsupportedScopes: Map<string, string> = new Map();
  private usageLimitCancellations: Map<string, UsageLimitWaitCancellation> = new Map();
  private localDeliveries: Map<string, Map<string, LocalInputDelivery>> = new Map();
  private durableInputConnections: Map<string, string> = new Map();

  attach(client: DlClient): void {
    if (this.client !== client) {
      if (this.client !== undefined) {
        this.pendingUnlocks.clear();
        this.localDeliveries.clear();
        this.durableInputConnections.clear();
        this.remoteEvidenceBySession.clear();
        this.remoteEvidenceEpochs.clear();
        this.remoteEvidenceEpochFloor = ++this.nextRemoteEvidenceEpoch;
        this.authorityEpochFloor = ++this.nextAuthorityEpoch;
        this.authorityEpochs.clear();
        this.dispatchEpochFloor = ++this.nextDispatchEpoch;
        this.dispatchEpochs.clear();
      }
      this.usageLimitScopeGeneration += 1;
      this.usageLimitCancelUnsupportedScopes.clear();
      this.usageLimitCancellations.clear();
    }
    this.client = client;
  }

  private taskMoveBlocked: (deviceId: string, sessionId: string) => boolean = () => false;

  setTaskMoveBlocked(resolve: (deviceId: string, sessionId: string) => boolean): void {
    this.taskMoveBlocked = resolve;
  }

  setLinkOpener(fn: (deviceId: string) => Promise<void>): void {
    this.linkOpener = fn;
  }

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

  hasHostQueue(sessionId: string, deviceId: string): boolean {
    return this.sessionDeviceMatches(sessionId, deviceId, true) && this.hostQueues.has(sessionId);
  }

  getProjection(sessionId: string, deviceId: string = ''): InputProjectionState {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) {
      const empty = new InputProjectionState();
      empty.sessionId = sessionId;
      return empty;
    }
    return this.projections.get(sessionId) ?? new InputProjectionState();
  }

  getUsageLimitWaitState(sessionId: string, deviceId: string): UsageLimitWaitState {
    const state = new UsageLimitWaitState();
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return state;
    const projection = this.getProjection(sessionId, deviceId);
    state.resumeAt = projection.usageLimitWait?.resumeAt ?? 0;
    state.visible = shouldShowUsageLimitWait(projection.error, projection.usageLimitWait);
    state.cancelSupported = this.client !== undefined
      && this.usageLimitCancelUnsupportedScopes.get(deviceId) !== this.usageLimitConnectionScope(deviceId);
    const operation = this.usageLimitCancellations.get(sessionId);
    if (operation !== undefined && this.usageLimitCancellationIsCurrent(sessionId, operation)
      && operation.deviceId === deviceId) {
      state.cancelling = operation.cancelling;
      if (operation.resumeAt === state.resumeAt
        && operation.authorityEpoch === this.captureAuthorityEpoch(sessionId)) {
        state.cancelError = operation.error;
      }
    }
    state.canCancel = state.visible && state.cancelSupported && !state.cancelling;
    return state;
  }

  isLocallyOwnedInput(deviceId: string, sessionId: string, clientId: string): boolean {
    return this.localDeliveries.get(sessionId)?.get(clientId)?.deviceId === deviceId
      || this.hasPersistedDocument(deviceId, sessionId, clientId);
  }

  getInputDeliveryState(sessionId: string, clientId: string, deviceId: string): InputDeliveryState {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return 'unknown';
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (delivery?.deviceId === deviceId) return delivery.state;
    return (this.remoteEvidenceBySession.get(sessionId)?.get(clientId) ?? 0) < 0 ? 'accepted' : 'unknown';
  }

  getInputDeliveryTrackingCount(sessionId: string, deviceId: string): number {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return 0;
    let count = 0;
    this.localDeliveries.get(sessionId)?.forEach((delivery: LocalInputDelivery) => {
      if (delivery.deviceId === deviceId) count += 1;
    });
    return count;
  }

  supportsDeliveryCheckAndRetry(deviceId: string, sessionId: string): boolean {
    const connection = this.durableInputConnections.get(deviceId);
    return connection !== undefined && connection === this.client?.connectionIdentity(deviceId)
      && this.sessionDeviceMatches(sessionId, deviceId);
  }

  showDeliveryCheckAndRetry(deviceId: string, sessionId: string, clientId: string): boolean {
    if (this.supportsDeliveryCheckAndRetry(deviceId, sessionId)) return true;
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    return delivery?.deviceId === deviceId && delivery.versionKnown;
  }

  canRetryInputDelivery(sessionId: string, clientId: string, deviceId: string): boolean {
    this.recoveredInputs(deviceId, sessionId);
    return this.sessionDeviceMatches(sessionId, deviceId) && !this.enqueueingClientIds.has(clientId)
      && this.localDeliveries.get(sessionId)?.get(clientId)?.connectionRecovery !== 'unconfirmed'
      && this.canSendInputDelivery(deviceId, sessionId, clientId);
  }

  getInputDeliveryClientIds(sessionId: string, deviceId: string): string[] {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return [];
    this.recoveredInputs(deviceId, sessionId);
    const deliveries = this.localDeliveries.get(sessionId);
    if (deliveries === undefined) return [];
    const candidates: string[] = [];
    const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    for (const item of waiting) candidates.push(item.clientId);
    this.enqueueingClientIds.forEach((clientId: string) => candidates.push(clientId));
    this.failedByClientId.forEach((_message: string, clientId: string) => candidates.push(clientId));
    deliveries.forEach((delivery: LocalInputDelivery) => {
      if (!delivery.historyConfirmed && delivery.state !== 'accepted' && delivery.state !== 'removed') {
        candidates.push(delivery.clientId);
      }
    });
    return boundedDeliveryClientIds(candidates.filter((clientId: string) => deliveries.get(clientId)?.deviceId === deviceId));
  }

  private inputProjectionQueryArgs(deviceId: string, sessionId: string): Object[] {
    const clientIds = this.getInputDeliveryClientIds(sessionId, deviceId);
    if (clientIds.length === 0) return [sessionId];
    const options: Record<string, Object> = {};
    options['deliveryClientIds'] = clientIds;
    return [sessionId, options];
  }

  /** 记下本次查询覆盖、且查询前没有投递在途的条目及其投递代次。 */
  private captureAbsenceCandidates(deviceId: string, sessionId: string, args: Object[]): Map<string, number> {
    const candidates = new Map<string, number>();
    const options = args.length > 1 ? args[1] : undefined;
    if (options === undefined || options === null || typeof options !== 'object' || Array.isArray(options)) {
      return candidates;
    }
    const deliveries = this.localDeliveries.get(sessionId);
    for (const clientId of readStringArray((options as Record<string, Object>)['deliveryClientIds'])) {
      const delivery = deliveries?.get(clientId);
      if (delivery === undefined || delivery.deviceId !== deviceId || delivery.sendingAttempts > 0
        || this.enqueueingClientIds.has(clientId)) continue;
      delivery.hostConfirmedAbsent = false;
      candidates.set(clientId, delivery.attemptToken);
    }
    return candidates;
  }

  /** 只有明确的 unknown 回执、且查询前后都没有新投递，才算电脑确认未收到。 */
  private noteHostConfirmedAbsence(deviceId: string, sessionId: string, candidates: Map<string, number>,
    projection: InputProjectionState): void {
    if (projection.inputDeliveryVersion !== 1 || candidates.size === 0) return;
    const deliveries = this.localDeliveries.get(sessionId);
    for (const receipt of projection.deliveryReceipts) {
      if (receipt.state !== 'unknown') continue;
      const token = candidates.get(receipt.clientId);
      const delivery = deliveries?.get(receipt.clientId);
      if (token === undefined || delivery === undefined || delivery.deviceId !== deviceId
        || delivery.attemptToken !== token || delivery.sendingAttempts > 0 || delivery.state !== 'unknown'
        || delivery.cancelled || delivery.hostObserved || delivery.historyConfirmed
        || this.enqueueingClientIds.has(receipt.clientId)) continue;
      delivery.hostConfirmedAbsent = true;
      delivery.absenceConnection = this.client?.connectionIdentity(deviceId) ?? '';
    }
  }

  private ownInputDelivery(deviceId: string, sessionId: string, clientId: string): void {
    if ((this.remoteEvidenceBySession.get(sessionId)?.get(clientId) ?? 0) < 0) return;
    let deliveries = this.localDeliveries.get(sessionId);
    if (deliveries === undefined) {
      deliveries = new Map<string, LocalInputDelivery>();
      this.localDeliveries.set(sessionId, deliveries);
    }
    if (deliveries.has(clientId)) return;
    const delivery = new LocalInputDelivery();
    delivery.deviceId = deviceId;
    delivery.clientId = clientId;
    delivery.order = ++this.deliveryOrder;
    delivery.versionKnown = this.supportsDeliveryCheckAndRetry(deviceId, sessionId);
    deliveries.set(clientId, delivery);
  }

  private canSendInputDelivery(deviceId: string, sessionId: string, clientId: string): boolean {
    if (this.taskMoveBlocked(deviceId, sessionId)) return false;
    if ((this.remoteEvidenceBySession.get(sessionId)?.get(clientId) ?? 0) !== 0) return false;
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (delivery === undefined || delivery.deviceId !== deviceId) {
      return !this.supportsDeliveryCheckAndRetry(deviceId, sessionId);
    }
    if (delivery.cancelled || delivery.historyConfirmed || delivery.hostObserved) return false;
    return !delivery.versionKnown || inputDeliveryResendAllowed(delivery.state,
      delivery.locallyProvenUnsent || (delivery.hostConfirmedAbsent
        && delivery.absenceConnection === this.client?.connectionIdentity(deviceId)));
  }

  private pruneConfirmedInputDeliveries(sessionId: string): void {
    const deliveries = this.localDeliveries.get(sessionId);
    if (deliveries === undefined) return;
    const projection = this.projections.get(sessionId);
    if (projection?.queueAbortPending === true) return;
    const referenced = new Set<string>();
    for (const item of projection?.pendingQueue ?? []) referenced.add(item.clientId);
    for (const row of projection?.unsentInputs ?? []) referenced.add(row.item.clientId);
    for (const clientId of projection?.steeringQueueClientIds ?? []) referenced.add(clientId);
    for (const clientId of projection?.queueEditLocks ?? []) referenced.add(clientId);
    for (const clientId of projection?.queueInteractionLocks ?? []) referenced.add(clientId);
    if (projection !== undefined && projection.continuationTurnClientId.length > 0) {
      referenced.add(projection.continuationTurnClientId);
    }
    for (const item of this.settlingBySession.get(sessionId) ?? []) referenced.add(item.clientId);
    for (const item of this.deferredBySession.get(sessionId) ?? []) referenced.add(item.clientId);
    for (const item of this.connectionWaitingBySession.get(sessionId) ?? []) referenced.add(item.clientId);
    const removable: string[] = [];
    deliveries.forEach((delivery: LocalInputDelivery, clientId: string) => {
      if (delivery.historyConfirmed && delivery.activeReferences === 0 && !referenced.has(clientId)
        && !this.enqueueingClientIds.has(clientId) && !this.failedByClientId.has(clientId)
        && !this.deferredDispatchClientIds.has(clientId) && !this.locallyRemovedClientIds.has(clientId)
        && !this.uncertainRemovalClientIds.has(clientId)) removable.push(clientId);
    });
    for (const clientId of removable) deliveries.delete(clientId);
    if (deliveries.size === 0) this.localDeliveries.delete(sessionId);
  }

  isLocallyFailed(clientId: string): boolean {
    return this.failedByClientId.has(clientId);
  }

  /** ACK 丢失后由消息历史确认已应用，移除仅供本地重试的失败气泡。 */
  resolveAppliedDelivery(sessionId: string, clientId: string, deviceId: string = ''): void {
    if (sessionId.length === 0 || clientId.length === 0) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.recordRemoteEvidence(sessionId, [clientId], true);
    let changed = false;
    const projection = this.projections.get(sessionId);
    if (projection !== undefined) {
      const pending = projection.pendingQueue.filter(
        (item: QueuedInputItem) => item.clientId !== clientId);
      if (pending.length !== projection.pendingQueue.length) {
        projection.pendingQueue = pending;
        this.bumpAuthorityEpoch(sessionId);
        this.projections.set(sessionId, projection);
        changed = true;
      }
    }
    const settling = this.settlingBySession.get(sessionId);
    if (settling !== undefined) {
      const next = settling.filter((item: QueuedInputItem) => item.clientId !== clientId);
      if (next.length !== settling.length) {
        this.clearSettlingClock(clientId);
        if (next.length > 0) this.settlingBySession.set(sessionId, next);
        else this.settlingBySession.delete(sessionId);
        changed = true;
      }
    }
    if (this.failedByClientId.delete(clientId)) changed = true;
    if (this.enqueueingClientIds.delete(clientId)) changed = true;
    if (this.locallyRemovedClientIds.delete(clientId)) changed = true;
    if (this.deferredDispatchClientIds.delete(clientId)) changed = true;
    const waiting = this.connectionWaitingBySession.get(sessionId);
    if (waiting !== undefined) {
      const next = waiting.filter((item: QueuedInputItem) => item.clientId !== clientId);
      if (next.length !== waiting.length) {
        this.replaceConnectionWaiting(sessionId, next);
        changed = true;
      }
    }
    this.pruneConfirmedInputDeliveries(sessionId);
    if (changed) this.notify();
  }

  clearLocalFailure(clientId: string): void {
    if (!this.failedByClientId.delete(clientId)) return;
    this.enqueueingClientIds.delete(clientId);
    this.notify();
  }

  markLocalFailure(
    sessionId: string,
    clientId: string,
    message: string,
    deviceId: string = '',
  ): void {
    if (sessionId.length === 0 || clientId.length === 0) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.restoreFailedQueueItem(deviceId, sessionId, clientId, message, null);
  }

  /** 新任务同步段先落乐观气泡，随后后台创建与 enqueue 复用同一 clientId。 */
  seedOptimisticText(
    deviceId: string,
    session: RemoteSession,
    text: string,
    images: RemoteImageRef[],
    stableClientId: string,
    replaceExisting: boolean = false,
    files: RemoteSerializedAttachment[] = [],
  ): void {
    if (session.id.length === 0 || stableClientId.length === 0) return;
    this.rememberSessionDevice(deviceId, session.id);
    if (!this.sessionDeviceMatches(session.id, deviceId)) return;
    if ((this.remoteEvidenceBySession.get(session.id)?.get(stableClientId) ?? 0) < 0) return;
    const existing = this.findItem(session.id, stableClientId, deviceId);
    if (existing !== null && !replaceExisting) {
      this.failedByClientId.delete(stableClientId);
      this.notify();
      return;
    }
    const serialized = new SerializedComposerDocument();
    serialized.text = text.trim();
    const reserved = this.outbox(deviceId).forSession(deviceId, session.id).find((row): boolean => row.item['clientId'] === stableClientId);
    const source = existing?.raw ?? reserved?.item;
    serialized.voiceDictation = source?.['voiceDictation'] === true;
    if (source !== undefined && typeof source['persistedContent'] === 'string') {
      try {
        const content = recordOrEmpty(JSON.parse(source['persistedContent'] as string) as Object);
        // These ranges refer to the exact reserved text, never to a newly edited draft.
        if (content['text'] === serialized.text) {
          serialized.quotesEncoded = content['quotesEncoded'] === true;
          if (Array.isArray(content['agentReferences'])) serialized.agentReferences = content['agentReferences'] as Object[];
          if (Array.isArray(content['pastedTextRanges'])) serialized.pastedTextRanges = content['pastedTextRanges'] as Object[];
          if (Array.isArray(content['slashCommandRanges'])) serialized.slashCommandRanges = content['slashCommandRanges'] as Object[];
        }
      } catch (_error) { /* Invalid persisted records are already excluded by the outbox loader. */ }
    }
    const item = this.buildQueuedMessage(session, serialized, images, files, stableClientId);
    this.ownInputDelivery(deviceId, session.id, item.clientId);
    const projection = this.getProjection(session.id, deviceId);
    projection.sessionId = session.id;
    if (existing !== null) {
      projection.pendingQueue = projection.pendingQueue.map((queued: QueuedInputItem) =>
        queued.clientId === stableClientId ? item : queued);
    } else {
      projection.pendingQueue = projection.pendingQueue.concat([item]);
    }
    this.bumpAuthorityEpoch(session.id);
    this.projections.set(session.id, projection);
    this.failedByClientId.delete(stableClientId);
    this.notify();
  }

  /**
   * 会话参数尚未权威就绪时只进入本地 outbox，不触发任何远端 RPC。
   * 创建管线收口后 enableDeferredDispatch 会按 FIFO 逐条交接给正常输入队列。
   */
  deferDocument(
    deviceId: string,
    session: RemoteSession,
    serialized: SerializedComposerDocument,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
    stableClientId: string = '',
  ): string {
    this.rememberSessionDevice(deviceId, session.id);
    if (!this.sessionDeviceMatches(session.id, deviceId, true)) return '';
    const current = this.deferredBySession.get(session.id) ?? [];
    if (stableClientId.length > 0 && current.some((item: QueuedInputItem): boolean =>
      item.clientId === stableClientId)) return stableClientId;
    const item = this.buildQueuedMessage(session, serialized, images, files, stableClientId);
    this.outbox(deviceId).put(deviceId, session.id, item.raw, false, true);
    this.noteLocalSend(item.clientId);
    this.ownInputDelivery(deviceId, session.id, item.clientId);
    this.deferredBySession.set(session.id, current.concat([item]));
    this.notify();
    return item.clientId;
  }

  /** 创建失败回编辑/首条发送失败时，把后续消息按原顺序交回页面统一恢复。 */
  takeDeferred(sessionId: string): QueuedInputItem[] {
    const items = this.deferredBySession.get(sessionId) ?? [];
    this.deferredBySession.delete(sessionId);
    this.deferredDispatchTargets.delete(sessionId);
    const deviceId = this.sessionDevices.get(sessionId) ?? '';
    for (const item of items) {
      this.outbox(deviceId).remove(deviceId, sessionId, item.clientId);
      this.releaseUpload(item.clientId, false);
    }
    if (items.length > 0) this.notify();
    return items;
  }

  /** 首条消息确认后解除 outbox 派发门；循环本身保证同一任务只存在一个 pump。 */
  enableDeferredDispatch(deviceId: string, session: RemoteSession): void {
    if (session.id.length === 0) return;
    this.rememberSessionDevice(deviceId, session.id);
    if (!this.sessionDeviceMatches(session.id, deviceId)) return;
    const target = new DeferredDispatchTarget();
    target.deviceId = deviceId;
    target.session = session;
    this.deferredDispatchTargets.set(session.id, target);
    void this.pumpDeferred(session.id);
  }

  /** pump 在途、失败队首或仍有本地条目时，新消息必须继续排在同一 FIFO 尾部。 */
  shouldDeferNewInput(sessionId: string): boolean {
    return this.deferredDispatchTargets.has(sessionId)
      || this.deferredPumps.has(sessionId)
      || (this.deferredBySession.get(sessionId)?.length ?? 0) > 0;
  }

  getBubbles(sessionId: string, deviceId: string = ''): PendingQueueBubble[] {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return [];
    const projection = this.getProjection(sessionId, deviceId);
    const bubbles: PendingQueueBubble[] = [];
    const settling = this.settlingBySession.get(sessionId) ?? [];
    for (let i = 0; i < settling.length; i++) {
      const item = settling[i];
      const bubble = new PendingQueueBubble();
      bubble.clientId = item.clientId;
      bubble.text = queuedInputDisplayText(item);
      bubble.phase = 'settling';
      bubble.images = item.images;
      bubble.files = item.files;
      bubbles.push(bubble);
    }
    const holdIndex = projection.pendingQueue.findIndex((item: QueuedInputItem) => item.raw['held'] === true);
    for (let i = 0; i < projection.pendingQueue.length; i++) {
      const item = projection.pendingQueue[i];
      const bubble = new PendingQueueBubble();
      bubble.clientId = item.clientId;
      bubble.text = queuedInputDisplayText(item);
      bubble.queueIndex = i + 1;
      if (projection.queueHoldPerMessage) bubble.hold = item.raw['held'] === true ? 'held' : 'available';
      else if (holdIndex >= 0 && i >= holdIndex) bubble.hold = i === holdIndex ? 'stop' : 'behind';
      bubble.images = item.images;
      bubble.files = item.files;
      bubble.errorText = this.failedByClientId.get(item.clientId) ?? '';
      bubble.workdirMissing = item.clientId === projection.workdirBlockedId;
      bubble.phase = pendingInputPhase(bubble.errorText.length > 0,
        this.enqueueingClientIds.has(item.clientId) || projection.steeringQueueClientIds.includes(item.clientId),
        projection.queueEditLocks.includes(item.clientId), isQueueEffectivelyPaused(projection));
      bubbles.push(bubble);
    }
    const deferred = this.deferredBySession.get(sessionId) ?? [];
    for (let i = 0; i < deferred.length; i++) {
      const item = deferred[i];
      const bubble = new PendingQueueBubble();
      bubble.clientId = item.clientId;
      bubble.text = queuedInputDisplayText(item);
      bubble.queueIndex = projection.pendingQueue.length + i + 1;
      bubble.images = item.images;
      bubble.files = item.files;
      bubble.errorText = this.failedByClientId.get(item.clientId) ?? '';
      bubble.phase = bubble.errorText ? 'failed' : this.preparingUploads.has(item.clientId) ? 'sending' : 'waiting';
      bubbles.push(bubble);
    }
    const connectionWaiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    const waitingDevice = deviceId || this.sessionDevices.get(sessionId) || '';
    const connectionReady = this.client?.getStatus(waitingDevice) === 'online' && !this.pausedDevices.has(waitingDevice);
    for (let i = 0; i < connectionWaiting.length; i++) {
      const item = connectionWaiting[i];
      const bubble = new PendingQueueBubble();
      bubble.clientId = item.clientId;
      bubble.text = queuedInputDisplayText(item);
      bubble.queueIndex = projection.pendingQueue.length + deferred.length + i + 1;
      bubble.images = item.images;
      bubble.files = item.files;
      bubble.errorText = this.failedByClientId.get(item.clientId) ?? '';
      if (bubble.errorText) bubble.phase = 'failed';
      else if (!connectionReady) bubble.phase = 'connection-waiting';
      else if (i > 0) bubble.phase = 'previous-waiting';
      else if (this.enqueueingClientIds.has(item.clientId) || this.preparingUploads.has(item.clientId)) bubble.phase = 'sending';
      else bubble.phase = 'connection-waiting';
      bubbles.push(bubble);
    }
    for (const item of this.recoveredInputs(deviceId, sessionId)) {
      if (bubbles.some((bubble: PendingQueueBubble) => bubble.clientId === item.clientId)) continue;
      const bubble = new PendingQueueBubble();
      bubble.clientId = item.clientId;
      bubble.text = queuedInputDisplayText(item);
      bubble.images = item.images;
      bubble.files = item.files;
      bubble.phase = this.preparingUploads.has(item.clientId) ? 'sending' : 'failed';
      bubble.errorText = this.failedByClientId.get(item.clientId) ?? '发送状态待核对，请连接原电脑后重试或移除';
      bubbles.push(bubble);
    }
    const ownerDeviceId = deviceId || this.sessionDevices.get(sessionId) || '';
    const retained = new Set<string>();
    for (const row of projection.unsentInputs) retained.add(row.item.clientId);
    const visible: PendingQueueBubble[] = [];
    for (const row of projection.unsentInputs) {
      const bubble = new PendingQueueBubble();
      bubble.clientId = row.item.clientId;
      bubble.text = queuedInputDisplayText(row.item);
      bubble.images = row.item.images;
      bubble.files = row.item.files;
      bubble.phase = 'unsent';
      bubble.unsentGeneration = row.generation;
      visible.push(bubble);
    }
    visible.push(...bubbles.filter((bubble: PendingQueueBubble): boolean => !retained.has(bubble.clientId)));
    for (const bubble of visible) {
      bubble.deliveryState = this.getInputDeliveryState(sessionId, bubble.clientId, ownerDeviceId);
      bubble.deliveryRetryAllowed = this.canRetryInputDelivery(sessionId, bubble.clientId, ownerDeviceId);
      if (bubble.errorText === 'DEVICE_OFFLINE' || bubble.errorText === 'PEER_UNREACHABLE') {
        bubble.errorText = '';
      }
      bubble.deliveryUnconfirmed = bubble.phase === 'failed'
        && this.localDeliveries.get(sessionId)?.get(bubble.clientId)?.connectionRecovery === 'unconfirmed';
      if (bubble.deliveryUnconfirmed) bubble.errorText = '';
      bubble.deliveryCheckAndRetry = this.showDeliveryCheckAndRetry(ownerDeviceId, sessionId, bubble.clientId);
    }
    return visible;
  }

  handleProjectionPush(payload: Object | undefined, deviceId: string = ''): void {
    const projection = parseInputProjection(payload, '');
    if (projection.sessionId.length === 0) return;
    let sourceDeviceId = deviceId;
    if (sourceDeviceId.length === 0 && payload !== undefined && typeof payload === 'object'
      && !Array.isArray(payload)) {
      sourceDeviceId = readStr(payload as Record<string, Object>, 'deviceId');
    }
    if (!this.sessionDeviceMatches(projection.sessionId, sourceDeviceId)) return;
    if (sourceDeviceId.length > 0) this.rememberSessionDevice(sourceDeviceId, projection.sessionId);
    this.bumpAuthorityEpoch(projection.sessionId);
    this.applyProjectionState(projection.sessionId, projection, sourceDeviceId);
    this.notify();
  }

  /**
   * 正式消息回流后移除所有本地过渡层，实现同 clientId 原位落定。
   * 页面每次刷新会带来完整历史窗口，因此这里只记账当前仍被本地队列追踪的 id，
   * 不会因为历史消息重复刷新而不断推进整个队列代次。
   */
  setDeliveredClientIds(sessionId: string, clientIds: Set<string>, deviceId: string = ''): void {
    if (sessionId.length === 0 || clientIds.size === 0) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.recoveredInputs(deviceId, sessionId);
    clientIds.forEach((clientId: string): void => {
      this.outbox(deviceId).acceptCreationFirst(deviceId, sessionId, clientId);
      this.outbox(deviceId).remove(deviceId, sessionId, clientId);
    });
    this.pruneFinishedCreation(deviceId, sessionId);
    const tracked = new Set<string>();
    this.localDeliveries.get(sessionId)?.forEach((delivery: LocalInputDelivery) => {
      if (!delivery.historyConfirmed && clientIds.has(delivery.clientId)) tracked.add(delivery.clientId);
    });
    const projection = this.getProjection(sessionId, deviceId);
    if (projection !== undefined) {
      for (const row of projection.unsentInputs) {
        if (clientIds.has(row.item.clientId)) tracked.add(row.item.clientId);
      }
      for (let i = 0; i < projection.pendingQueue.length; i++) {
        const id = projection.pendingQueue[i].clientId;
        if (clientIds.has(id)) tracked.add(id);
      }
    }
    const settling = this.settlingBySession.get(sessionId);
    if (settling !== undefined) {
      for (let i = 0; i < settling.length; i++) {
        const id = settling[i].clientId;
        if (clientIds.has(id)) tracked.add(id);
      }
    }
    const connectionWaiting = this.connectionWaitingBySession.get(sessionId);
    if (connectionWaiting !== undefined) {
      for (let i = 0; i < connectionWaiting.length; i++) {
        const id = connectionWaiting[i].clientId;
        if (clientIds.has(id)) tracked.add(id);
      }
    }
    this.deferredDispatchClientIds.forEach((clientId: string) => {
      if (clientIds.has(clientId)) tracked.add(clientId);
    });
    if (tracked.size === 0) return;
    const delivered: string[] = [];
    tracked.forEach((clientId: string) => delivered.push(clientId));
    this.recordRemoteEvidence(sessionId, delivered, true);
    let changed = false;
    if (projection !== undefined) {
      const remaining = projection.unsentInputs.filter((row: UnsentInput): boolean => !tracked.has(row.item.clientId));
      if (remaining.length !== projection.unsentInputs.length) {
        projection.unsentInputs = remaining;
        changed = true;
      }
      const nextPending = projection.pendingQueue.filter(
        (item: QueuedInputItem) => !tracked.has(item.clientId));
      if (nextPending.length !== projection.pendingQueue.length) {
        projection.pendingQueue = nextPending;
        this.projections.set(sessionId, projection);
        changed = true;
      }
    }
    if (settling !== undefined && settling.length > 0) {
      const next = settling.filter((item: QueuedInputItem) => !tracked.has(item.clientId));
      if (next.length !== settling.length) {
        for (let i = 0; i < settling.length; i++) {
          if (tracked.has(settling[i].clientId)) this.clearSettlingClock(settling[i].clientId);
        }
        if (next.length > 0) this.settlingBySession.set(sessionId, next);
        else this.settlingBySession.delete(sessionId);
        changed = true;
      }
    }
    if (connectionWaiting !== undefined) {
      const next = connectionWaiting.filter((item: QueuedInputItem) => !tracked.has(item.clientId));
      if (next.length !== connectionWaiting.length) {
        this.replaceConnectionWaiting(sessionId, next);
        changed = true;
      }
    }
    tracked.forEach((clientId: string) => this.clearTransientClient(clientId));
    this.pruneConfirmedInputDeliveries(sessionId);
    if (this.releaseConfirmedDeferredClients(sessionId, tracked)) changed = true;
    if (changed) {
      this.notify();
      void this.pumpDeferred(sessionId);
      void this.pumpConnectionWaiting(sessionId);
    }
  }

  private applyProjectionState(
    sessionId: string,
    next: InputProjectionState,
    deviceId: string = '',
  ): void {
    const ownerDeviceId = deviceId || this.sessionDevices.get(sessionId) || '';
    if (next.heldByHost) cancelSessionStart(liveActivityKey(ownerDeviceId, sessionId));
    if (!this.allowsUnsent(ownerDeviceId)) next.unsentInputs = [];
    const retained = new Set<string>(next.withdrawnQueueClientIds);
    for (const id of next.withdrawnQueueClientIds) this.clearSettlingClock(id);
    for (const row of next.unsentInputs) {
      const id = row.item.clientId;
      retained.add(id);
      this.clearSettlingClock(id);
      this.clearTransientClient(id);
      this.deferredDispatchClientIds.delete(id);
    }
    if (retained.size > 0) {
      for (const bucket of [this.settlingBySession, this.deferredBySession, this.connectionWaitingBySession]) {
        const remaining = (bucket.get(sessionId) ?? []).filter((item: QueuedInputItem): boolean => !retained.has(item.clientId));
        if (bucket === this.connectionWaitingBySession) this.replaceConnectionWaiting(sessionId, remaining);
        else if (remaining.length > 0) bucket.set(sessionId, remaining);
        else bucket.delete(sessionId);
      }
    }
    next.deliveryReceipts = next.deliveryReceipts.filter((receipt: InputDeliveryReceipt): boolean =>
      !retained.has(receipt.clientId));
    next.pendingQueue = next.pendingQueue.filter((item: QueuedInputItem): boolean => !retained.has(item.clientId));
    this.applyInputDeliveryReceipts(sessionId, next, ownerDeviceId);
    const previous = this.projections.get(sessionId);
    if (next.restoredQuestionClientIds === undefined) {
      next.restoredQuestionClientIds = previous?.restoredQuestionClientIds;
      next.restoredQuestionBatch = previous?.restoredQuestionBatch ?? '';
    } else {
      next.restoredQuestionClientIds = next.restoredQuestionClientIds.filter((id: string): boolean =>
        !this.handledRestored(ownerDeviceId, sessionId, id));
    }
    const known = previous?.clearBoundaryMs;
    if (next.clearBoundaryMs === undefined) next.clearBoundaryMs = known;
    else if (typeof known === 'number') next.clearBoundaryMs = Math.max(known, next.clearBoundaryMs ?? 0);
    if (typeof next.clearBoundaryMs === 'number' && next.clearBoundaryMs !== known) {
      const boundary = next.clearBoundaryMs;
      const retainedRows = (this.settlingBySession.get(sessionId) ?? []).filter((item: QueuedInputItem): boolean => {
        if (Date.parse(item.createdAt) <= boundary) {
          this.clearSettlingClock(item.clientId);
          return false;
        }
        return true;
      });
      if (retainedRows.length) this.settlingBySession.set(sessionId, retainedRows);
      else this.settlingBySession.delete(sessionId);
    }
    const failed: QueuedInputItem[] = [];
    if (previous !== undefined && previous.pendingQueue.length > 0) {
      const nextIds = new Set<string>();
      for (let i = 0; i < next.pendingQueue.length; i++) nextIds.add(next.pendingQueue[i].clientId);
      const vanished: QueuedInputItem[] = [];
      let prefix = true;
      for (let i = 0; i < previous.pendingQueue.length; i++) {
        const item = previous.pendingQueue[i];
        if (nextIds.has(item.clientId)) {
          prefix = false;
          if (previous.queueHoldPerMessage && item.raw['held'] === true) continue;
          break;
        }
        if (!prefix && item.raw['held'] === true) continue;
        if (!retained.has(item.clientId) && !this.locallyRemovedClientIds.has(item.clientId)) vanished.push(item);
      }
      // steer 可以从中段移除，按上一投影的 steering id 单独补入 settling。
      for (let i = 0; i < previous.steeringQueueClientIds.length; i++) {
        const clientId = previous.steeringQueueClientIds[i];
        if (nextIds.has(clientId) || retained.has(clientId) || this.locallyRemovedClientIds.has(clientId)
          || vanished.some((item: QueuedInputItem) => item.clientId === clientId)) continue;
        const item = previous.pendingQueue.find((row: QueuedInputItem) => row.clientId === clientId);
        if (item !== undefined) vanished.push(item);
      }
      if (vanished.length > 0) {
        const existing = this.settlingBySession.get(sessionId) ?? [];
        const merged = existing.slice();
        for (let i = 0; i < vanished.length; i++) {
          const id = vanished[i].clientId;
          if (next.deliveryReceipts.some((receipt: InputDeliveryReceipt): boolean =>
            receipt.clientId === id && receipt.state === 'removed')) continue;
          if (typeof next.clearBoundaryMs === 'number' && Date.parse(vanished[i].createdAt) <= next.clearBoundaryMs) continue;
          if (this.failedByClientId.has(id)) {
            failed.push(vanished[i]);
            continue;
          }
          if (!merged.some((item: QueuedInputItem) => item.clientId === vanished[i].clientId)) {
            merged.push(vanished[i]);
            this.noteSettlingAdded(deviceId, sessionId, vanished[i].clientId);
          }
        }
        if (merged.length) this.settlingBySession.set(sessionId, merged);
      }
    }
    let removalResolved = false;
    this.locallyRemovedClientIds.forEach((clientId: string) => {
      const remains = next.pendingQueue.some(
        (item: QueuedInputItem) => item.clientId === clientId);
      if (!remains) {
        // 权威缺席确认 remove 已生效；不能再生成 settling 幽灵行，也不能继续挡住 FIFO。
        this.clearTransientClient(clientId);
        removalResolved = true;
      } else if (this.uncertainRemovalClientIds.delete(clientId)) {
        // 补拉失败后第一次权威“仍存在”裁决 remove 未生效，恢复普通队列语义。
        this.locallyRemovedClientIds.delete(clientId);
        removalResolved = true;
      }
    });
    this.projections.set(sessionId, next);
    this.hostQueues.add(sessionId);
    if (ownerDeviceId) this.removeOutboxIfHostOwns(ownerDeviceId, sessionId, next);
    this.reconcileTransientState(next);
    this.recordRemoteEvidence(
      sessionId,
      next.pendingQueue.map((item: QueuedInputItem) => item.clientId)
        .concat(next.unsentInputs.map((row: UnsentInput): string => row.item.clientId)),
      false,
    );
    if (failed.length) next.pendingQueue = next.pendingQueue.concat(failed);
    if (removalResolved) void this.pumpDeferred(sessionId);
  }

  private applyInputDeliveryReceipts(sessionId: string, projection: InputProjectionState, deviceId: string): void {
    if (projection.inputDeliveryVersion !== 1) return;
    const ownerDeviceId = deviceId.length > 0 ? deviceId : this.sessionDevices.get(sessionId) ?? '';
    const deliveries = this.localDeliveries.get(sessionId);
    if (deliveries === undefined) return;
    deliveries.forEach((delivery: LocalInputDelivery) => {
      if (delivery.deviceId === ownerDeviceId) delivery.versionKnown = true;
    });
    const confirmed: string[] = [];
    for (const receipt of projection.deliveryReceipts) {
      const delivery = deliveries.get(receipt.clientId);
      if (delivery === undefined || delivery.deviceId !== ownerDeviceId) continue;
      if (inputDeliveryStateRank(receipt.state) > inputDeliveryStateRank(delivery.state)) delivery.state = receipt.state;
      if (delivery.state === 'unknown') continue;
      const clientId = receipt.clientId;
      confirmed.push(clientId);
      const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
      const deferred = this.deferredBySession.get(sessionId) ?? [];
      const localItem = waiting.find((item: QueuedInputItem) => item.clientId === clientId)
        ?? deferred.find((item: QueuedInputItem) => item.clientId === clientId);
      const nextWaiting = waiting.filter((item: QueuedInputItem) => item.clientId !== clientId);
      this.replaceConnectionWaiting(sessionId, nextWaiting);
      const nextDeferred = deferred.filter((item: QueuedInputItem) => item.clientId !== clientId);
      if (nextDeferred.length > 0) this.deferredBySession.set(sessionId, nextDeferred);
      else this.deferredBySession.delete(sessionId);
      this.enqueueingClientIds.delete(clientId);
      this.failedByClientId.delete(clientId);
      if (delivery.state === 'removed') {
        this.removeLocalProjectionItem(ownerDeviceId, sessionId, clientId);
        projection.pendingQueue = projection.pendingQueue.filter((item: QueuedInputItem) => item.clientId !== clientId);
        this.clearTransientClient(clientId);
      } else if (localItem !== undefined
        && !projection.pendingQueue.some((item: QueuedInputItem) => item.clientId === clientId)
        && this.findItem(sessionId, clientId, ownerDeviceId) === null) {
        const settling = this.settlingBySession.get(sessionId) ?? [];
        if (!settling.some((item: QueuedInputItem) => item.clientId === clientId)) {
          this.settlingBySession.set(sessionId, settling.concat([localItem]));
          this.noteSettlingAdded(ownerDeviceId, sessionId, clientId);
        }
      }
    }
    if (confirmed.length > 0) this.recordRemoteEvidence(sessionId, confirmed, false);
  }

  private reconcileTransientState(projection: InputProjectionState): void {
    const ids = new Set<string>();
    for (let i = 0; i < projection.pendingQueue.length; i++) {
      ids.add(projection.pendingQueue[i].clientId);
    }
    for (const row of projection.unsentInputs) ids.add(row.item.clientId);
    if (projection.inputDeliveryVersion === 1) {
      for (const receipt of projection.deliveryReceipts) {
        if (receipt.state !== 'unknown' && this.localDeliveries.get(projection.sessionId)?.has(receipt.clientId)) {
          ids.add(receipt.clientId);
        }
      }
    }
    const resolvedEnqueues: string[] = [];
    this.enqueueingClientIds.forEach((clientId: string) => {
      if (ids.has(clientId)) resolvedEnqueues.push(clientId);
    });
    for (let i = 0; i < resolvedEnqueues.length; i++) {
      this.enqueueingClientIds.delete(resolvedEnqueues[i]);
      this.failedByClientId.delete(resolvedEnqueues[i]);
    }
    if (this.releaseConfirmedDeferredClients(projection.sessionId, ids)) {
      void this.pumpDeferred(projection.sessionId);
    }
    this.pruneConfirmedInputDeliveries(projection.sessionId);
  }

  /** projection 或正式 transcript 命中 clientId 即是 ACK 丢失路径的权威成功证明。 */
  private releaseConfirmedDeferredClients(sessionId: string, clientIds: Set<string>): boolean {
    let changed = false;
    const confirmed: string[] = [];
    this.deferredDispatchClientIds.forEach((clientId: string) => {
      if (clientIds.has(clientId)) confirmed.push(clientId);
    });
    for (let i = 0; i < confirmed.length; i++) {
      this.deferredDispatchClientIds.delete(confirmed[i]);
      this.enqueueingClientIds.delete(confirmed[i]);
      this.failedByClientId.delete(confirmed[i]);
      changed = true;
    }
    return changed;
  }

  async refresh(
    deviceId: string,
    sessionId: string,
    expectedDispatchEpoch: number = -1,
  ): Promise<boolean> {
    if (expectedDispatchEpoch >= 0
      && !this.dispatchEpochIsCurrent(sessionId, expectedDispatchEpoch)) return false;
    this.rememberSessionDevice(deviceId, sessionId);
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return false;
    const operationKey = JSON.stringify([this.client?.connectionIdentity(deviceId) ?? '',
      this.captureAuthorityEpoch(sessionId), expectedDispatchEpoch]) + '\u0001' + inputQueueScopeKey(deviceId, sessionId);
    const existing = this.refreshOperations.get(operationKey);
    if (existing !== undefined) {
      return await existing;
    }
    const operation = this.refreshOnce(deviceId, sessionId, expectedDispatchEpoch);
    this.refreshOperations.set(operationKey, operation);
    try {
      return await operation;
    } finally {
      if (this.refreshOperations.get(operationKey) === operation) {
        this.refreshOperations.delete(operationKey);
      }
    }
  }

  private async refreshOnce(
    deviceId: string,
    sessionId: string,
    expectedDispatchEpoch: number = -1,
  ): Promise<boolean> {
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const scopeGeneration = this.usageLimitScopeGeneration;
    const client = this.client;
    try {
      if (expectedDispatchEpoch >= 0
        && !this.dispatchEpochIsCurrent(sessionId, expectedDispatchEpoch)) return false;
      if (this.linkOpener !== undefined) await this.linkOpener(deviceId);
      if (expectedEpoch !== this.captureAuthorityEpoch(sessionId)) return false;
      const connection = this.client?.connectionIdentity(deviceId);
      const preSend = (): void => {
        if (scopeGeneration !== this.usageLimitScopeGeneration || client !== this.client
          || connection !== this.client?.connectionIdentity(deviceId)
          || expectedEpoch !== this.captureAuthorityEpoch(sessionId)
          || !this.sessionDeviceMatches(sessionId, deviceId)) {
          throw new DlError('CANCELLED', 'Input projection scope changed', false);
        }
      };
      const queryArgs = this.inputProjectionQueryArgs(deviceId, sessionId);
      const absenceCandidates = this.captureAbsenceCandidates(deviceId, sessionId, queryArgs);
      const result = await this.invoke(deviceId, 'maker:input:get-projection', queryArgs, preSend);
      if (expectedDispatchEpoch >= 0
        && !this.dispatchEpochIsCurrent(sessionId, expectedDispatchEpoch)) return false;
      if (connection !== this.client?.connectionIdentity(deviceId)) return false;
      if (scopeGeneration !== this.usageLimitScopeGeneration || client !== this.client) return false;
      const projection = parseInputProjection(result, sessionId);
      if (projection.sessionId !== sessionId) return false;
      const raw = recordOrEmpty(result);
      if (projection.inputDeliveryVersion !== 1 && raw['sessionId'] === sessionId && Array.isArray(raw['pendingQueue'])) {
        const deliveries = this.localDeliveries.get(sessionId);
        for (const id of Array.from(absenceCandidates.keys())) {
          if (deliveries?.get(id)?.connectionRecovery === 'unconfirmed' && !projectionContainsInput(raw, id)) {
            projection.legacyMisses.add(id);
          }
        }
      }
      const accepted = this.applyProjectionIfCurrent(
        sessionId, projection, expectedEpoch, deviceId);
      if (accepted) {
        this.noteHostConfirmedAbsence(deviceId, sessionId, absenceCandidates, projection);
        this.readRetries.cancel(sessionId);
        this.notify();
      }
      return accepted;
    } catch (e) {
      this.readRetries.schedule(sessionId, (): boolean => this.client?.getStatus(deviceId) === 'online'
        && this.deliveryTargets().get(sessionId) === deviceId
        && this.captureAuthorityEpoch(sessionId) === expectedEpoch,
        (): void => { void this.refreshThenPumpConnection(deviceId, sessionId); });
      return false;
    }
  }

  clearSession(sessionId: string, deviceId: string = ''): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.localDeliveries.delete(sessionId);
    // 保留 per-session tombstone；clear 前启动的旧请求不得在同 id 重建后复活。
    this.bumpAuthorityEpoch(sessionId);
    this.bumpDispatchEpoch(sessionId);
    this.deferredPumpRestartSessions.delete(sessionId);
    this.dropProjection(sessionId);
    this.clearConnectionWaiting(sessionId);
    // clearSession 是页面/本地创建失败的终点；若保留 active target，下一次 relay
    // 恢复会把已离开的任务重新加入补拉集合，并重新建立已清掉的设备归属。
    this.activeTargets.delete(sessionId);
    this.sessionDevices.delete(sessionId);
    this.clearRemoteEvidence(sessionId);
    const refreshSuffix = '\u0000' + sessionId;
    this.refreshOperations.forEach((_operation: Promise<boolean>, key: string) => {
      if (deviceId.length === 0
        ? key.endsWith(refreshSuffix)
        : key.endsWith('\u0001' + inputQueueScopeKey(deviceId, sessionId))) {
        this.refreshOperations.delete(key);
      }
    });
    this.notify();
  }

  /** 创建失败/不确定发送只清投影，保留活动页面的设备归属供后续补拉。 */
  discardProjection(sessionId: string, deviceId: string = ''): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.bumpDispatchEpoch(sessionId);
    this.deferredPumpRestartSessions.delete(sessionId);
    this.dropProjection(sessionId);
    this.bumpAuthorityEpoch(sessionId);
    this.notify();
  }

  /** 页面打开/关闭登记。相同任务可由折叠屏多个宿主同时持有，按页面编号释放。 */
  activateSession(deviceId: string, sessionId: string, owner: string = ''): void {
    if (deviceId.length === 0 || sessionId.length === 0) return;
    this.rememberSessionDevice(deviceId, sessionId);
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return;
    for (const record of this.outbox(deviceId).forSession(deviceId, sessionId)) {
      if (record.connectionRecovery !== 'waiting') continue;
      const item = parseQueuedInputItem(record.item);
      if (item && !this.connectionWaitingBySession.get(sessionId)?.some((row: QueuedInputItem): boolean =>
        row.clientId === item.clientId) && !this.enqueueingClientIds.has(item.clientId)) {
        this.ownInputDelivery(deviceId, sessionId, item.clientId);
        this.parkForConnection(deviceId, sessionId, item);
      }
    }
    const target = this.activeTargets.get(sessionId) ?? new ActiveInputTarget();
    target.deviceId = deviceId;
    target.owners.add(owner);
    this.activeTargets.set(sessionId, target);
  }

  deactivateSession(deviceId: string, sessionId: string, owner: string = ''): void {
    const target = this.activeTargets.get(sessionId);
    if (target === undefined || target.deviceId !== deviceId) return;
    if (!target.owners.delete(owner)) return;
    if (target.owners.size === 0) this.activeTargets.delete(sessionId);
    this.pruneConfirmedInputDeliveries(sessionId);
  }

  private deliveryTargets(): Map<string, string> {
    const devices = new Map<string, string>();
    this.activeTargets.forEach((target: ActiveInputTarget, id: string): void => { devices.set(id, target.deviceId); });
    this.connectionDispatchTargets.forEach((target: ConnectionDispatchTarget, id: string): void => { devices.set(id, target.deviceId); });
    const now = Date.now();
    this.localDeliveries.forEach((deliveries: Map<string, LocalInputDelivery>, sessionId: string): void => {
      for (const delivery of deliveries.values()) {
        if (delivery.autoRetryUntil > now && !delivery.hostObserved && !delivery.cancelled) {
          devices.set(sessionId, delivery.deviceId);
          break;
        }
      }
    });
    return devices;
  }

  /** Relay 重连后补拉当前打开任务的输入投影。 */
  async resyncActiveSessions(ownerOnly: boolean = false): Promise<void> {
    if (!ownerOnly) this.readRetries.clear();
    const pending: Promise<void>[] = [];
    this.pendingUnlocks.forEach((unlock: PendingUnlock): void => {
      if (!ownerOnly || invokePhysicalPeerId(unlock.device) === unlock.device) pending.push(this.retryUnlock(unlock));
    });
    this.deliveryTargets().forEach((device: string, sessionId: string) => {
      if (ownerOnly && invokePhysicalPeerId(device) !== device) return;
      if (ownerOnly) this.readRetries.cancel(sessionId);
      pending.push(this.refreshThenPumpConnection(device, sessionId));
    });
    await Promise.all(pending);
  }

  async resyncDevice(deviceId: string): Promise<void> {
    this.unavailableDevices.delete(deviceId);
    this.pausedDevices.delete(deviceId);
    const pending: Promise<void>[] = [];
    this.pendingUnlocks.forEach((unlock: PendingUnlock): void => {
      if (unlock.device === deviceId) pending.push(this.retryUnlock(unlock));
    });
    this.deliveryTargets().forEach((device: string, sessionId: string) => {
      if (device === deviceId) {
        pending.push(this.refreshThenPumpConnection(deviceId, sessionId));
      }
    });
    await Promise.all(pending);
  }

  async refreshThenPumpConnection(deviceId: string, sessionId: string): Promise<void> {
    const refreshed = await this.refresh(deviceId, sessionId);
    if (!refreshed) return;
    if (this.supportsDeliveryCheckAndRetry(deviceId, sessionId)) {
      const deliveries = this.localDeliveries.get(sessionId);
      for (const delivery of Array.from(deliveries?.values() ?? [])) {
        if (delivery.deviceId !== deviceId || delivery.autoRetryUntil <= Date.now()
          || !this.failedByClientId.has(delivery.clientId) || !delivery.hostConfirmedAbsent) continue;
        await this.retry(deviceId, sessionId, delivery.clientId, delivery.autoRetryUntil).catch(() => undefined);
      }
    } else {
      const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
      for (const item of waiting) {
        const delivery = this.localDeliveries.get(sessionId)?.get(item.clientId);
        if (delivery?.connectionRecovery !== 'waiting' || this.connectionEditLeases.has(item.clientId)) continue;
        if (!delivery.hostObserved) {
          if (!await this.legacyHistoryMissing(deviceId, sessionId, delivery)) continue;
          this.outbox(deviceId).put(deviceId, sessionId, item.raw, false, false, '', false, 0, 'unconfirmed');
          delivery.connectionRecovery = 'unconfirmed';
        }
        this.replaceConnectionWaiting(sessionId, (this.connectionWaitingBySession.get(sessionId) ?? [])
          .filter((row: QueuedInputItem): boolean => row.clientId !== item.clientId));
        this.notify();
      }
    }
    const head = this.connectionWaitingBySession.get(sessionId)?.[0];
    if (head?.raw['pendingUpload'] === true && this.failedByClientId.has(head.clientId)) {
      await this.retry(deviceId, sessionId, head.clientId);
    } else {
      await this.pumpConnectionWaiting(sessionId);
    }
  }

  pauseDevice(deviceId: string): void {
    if (this.unavailableDevices.has(deviceId) || this.pausedDevices.has(deviceId)) return;
    this.pausedDevices.add(deviceId);
    this.sessionDevices.forEach((device: string, sessionId: string): void => {
      if (device !== deviceId) return;
      this.bumpAuthorityEpoch(sessionId);
      this.bumpDispatchEpoch(sessionId);
    });
    this.notify();
  }

  invalidateDevice(deviceId: string): void {
    this.durableInputConnections.delete(deviceId);
    this.pausedDevices.delete(deviceId);
    if (deviceId.length > 0) this.unavailableDevices.add(deviceId);
    for (const unlock of Array.from(this.pendingUnlocks)) {
      if (unlock.device === deviceId) this.pendingUnlocks.delete(unlock);
    }
    let changed = false;
    const sessionIds: string[] = [];
    this.sessionDevices.forEach((ownerDeviceId: string, sessionId: string) => {
      if (ownerDeviceId === deviceId) sessionIds.push(sessionId);
    });
    for (let i = 0; i < sessionIds.length; i++) {
      const sessionId = sessionIds[i];
      this.localDeliveries.delete(sessionId);
      this.dropProjection(sessionId);
      this.clearConnectionWaiting(sessionId);
      this.deferredPumpRestartSessions.delete(sessionId);
      this.sessionDevices.delete(sessionId);
      const active = this.activeTargets.get(sessionId);
      if (active !== undefined && active.deviceId === deviceId) {
        this.activeTargets.delete(sessionId);
      }
      this.bumpAuthorityEpoch(sessionId);
      this.bumpDispatchEpoch(sessionId);
      changed = true;
    }
    if (changed) this.notify();
  }

  /** Explicitly stopping/replacing the owner relay cannot transfer its in-memory
   * deferred inputs to a different route. Durable records stay in their old scope. */
  invalidateOwnerDevices(): void {
    const devices: Set<string> = new Set();
    this.sessionDevices.forEach((device: string): void => { if (invokePhysicalPeerId(device) === device) devices.add(device); });
    devices.forEach((device: string): void => this.invalidateDevice(device));
  }

  reconcileDeviceSnapshot(seenDeviceIds: Set<string>, availableDeviceIds: Set<string>,
    offlineDeviceIds: Set<string> = new Set<string>()): void {
    const invalidDevices = new Set<string>();
    this.sessionDevices.forEach((deviceId: string) => {
      if (invokePhysicalPeerId(deviceId) === deviceId && (!seenDeviceIds.has(deviceId) || !availableDeviceIds.has(deviceId))) {
        invalidDevices.add(deviceId);
      }
    });
    invalidDevices.forEach((deviceId: string) => {
      if (offlineDeviceIds.has(deviceId)) this.pauseDevice(deviceId);
      else this.invalidateDevice(deviceId);
    });
    availableDeviceIds.forEach((deviceId: string) => {
      void this.resyncDevice(deviceId);
    });
  }

  /** socket 断开使所有在途快照失权，但保留最后投影供离线 UI 平滑展示。 */
  invalidateActiveAuthorities(): void {
    this.deliveryTargets().forEach((device: string, sessionId: string) => {
      if (invokePhysicalPeerId(device) !== device) return;
      this.bumpAuthorityEpoch(sessionId);
      this.bumpDispatchEpoch(sessionId);
    });
  }

  captureAuthorityEpoch(sessionId: string): number {
    return this.authorityEpochs.get(sessionId) ?? this.authorityEpochFloor;
  }

  invalidateAuthority(sessionId: string, deviceId: string = ''): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.bumpAuthorityEpoch(sessionId);
  }

  /** maker 终态是 continuation owner 的权威 fence；即使 clear push 丢失也要收口。 */
  noteTurnTerminal(sessionId: string, deviceId: string = ''): void {
    if (sessionId.length === 0) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.bumpAuthorityEpoch(sessionId);
    const current = this.getProjection(sessionId, deviceId);
    if (current !== undefined && current.continuationTurnClientId.length > 0) {
      current.continuationTurnClientId = '';
      this.projections.set(sessionId, current);
      this.notify();
    }
  }

  /** 全局登出/账号切换使用的代次地板；旧请求不能给重建后的同名任务灌回数据。 */
  clearAll(): void {
    this.uploads.forEach((batch: NewSessionAttachments): void => batch.cancel());
    this.uploads.clear();
    this.preparingUploads.clear();
    this.pendingUnlocks.clear();
    this.suspendedEdits.clear();
    this.ownedEditLocks.clear();
    this.localDeliveries.clear();
    this.durableInputConnections.clear();
    this.usageLimitScopeGeneration += 1;
    this.usageLimitCancelUnsupportedScopes.clear();
    this.usageLimitCancellations.clear();
    this.readRetries.clear();
    this.projections.clear();
    this.hostQueues.clear();
    this.restoredHandled.clear();
    this.restoredSubmitting.clear();
    this.settlingBySession.clear();
    this.settlingAnchors.clear();
    this.settlingExpiryTimers.forEach((timer: number) => clearTimeout(timer));
    this.settlingExpiryTimers.clear();
    this.deferredBySession.clear();
    this.deferredDispatchTargets.clear();
    this.deferredPumps.clear();
    this.deferredPumpRestartSessions.clear();
    this.deferredDispatchClientIds.clear();
    // 先复制 key，再清理每个等待队列；不要在 Map.forEach 中删除当前 Map 项，
    // ArkTS/JS 对这种边遍历边修改的行为没有跨运行时一致保证，可能漏清尾项。
    const waitingSessionIds: string[] = [];
    this.connectionWaitingBySession.forEach((_items: QueuedInputItem[], sessionId: string) => {
      waitingSessionIds.push(sessionId);
    });
    for (let i = 0; i < waitingSessionIds.length; i++) {
      this.clearConnectionWaiting(waitingSessionIds[i]);
    }
    this.connectionWaitingBySession.clear();
    this.connectionDispatchTargets.clear();
    this.connectionPumps.clear();
    this.enqueueingClientIds.clear();
    this.failedByClientId.clear();
    this.locallyRemovedClientIds.clear();
    this.uncertainRemovalClientIds.clear();
    this.activeTargets.clear();
    this.sessionDevices.clear();
    this.unavailableDevices.clear();
    this.pausedDevices.clear();
    this.connectionEditLeases.clear();
    this.refreshOperations.clear();
    this.authorityEpochFloor = ++this.nextAuthorityEpoch;
    this.authorityEpochs.clear();
    this.dispatchEpochFloor = ++this.nextDispatchEpoch;
    this.dispatchEpochs.clear();
    this.remoteEvidenceBySession.clear();
    this.remoteEvidenceEpochs.clear();
    this.remoteEvidenceEpochFloor = ++this.nextRemoteEvidenceEpoch;
    this.notify();
  }

  private restoredHandled: Set<string> = new Set();
  private restoredSubmitting: Set<string> = new Set();

  handledRestored(device: string, sessionId: string, id: string): boolean {
    return this.restoredHandled.has(inputQueueScopeKey(device, sessionId) + ':' + id);
  }

  finishRestored(device: string, sessionId: string, id: string): void {
    const projection = this.getProjection(sessionId, device);
    this.restoredHandled.add(inputQueueScopeKey(device, sessionId) + ':' + id);
    if (!projection.restoredQuestionClientIds?.includes(id)) return;
    projection.restoredQuestionClientIds = projection.restoredQuestionClientIds.filter((key: string): boolean => key !== id);
    this.notify();
  }

  async dismissRestored(device: string, sessionId: string, batch: string): Promise<boolean> {
    const generation = this.usageLimitScopeGeneration;
    if (!batch || this.getProjection(sessionId, device).restoredQuestionBatch !== batch) return false;
    const result = await this.invoke(device, 'agent-island:completion-action', [sessionId, 'dismiss-restored-questions', batch]);
    if (!result || generation !== this.usageLimitScopeGeneration) return false;
    const projection = this.getProjection(sessionId, device);
    if (projection.restoredQuestionBatch === batch) {
      for (const id of projection.restoredQuestionClientIds ?? []) this.finishRestored(device, sessionId, id);
    }
    return true;
  }

  async answerRestored(device: string, session: RemoteSession, id: string, replyId: string, display: string,
    text: string, running: boolean): Promise<string> {
    const sessionId = session.id;
    const key = inputQueueScopeKey(device, sessionId) + ':' + id;
    const generation = this.usageLimitScopeGeneration;
    const active = (): boolean => generation === this.usageLimitScopeGeneration
      && this.getProjection(sessionId, device).restoredQuestionClientIds?.includes(id) === true;
    if (!active() || this.restoredSubmitting.has(key)) return 'stale';
    this.restoredSubmitting.add(key);
    let sending = false;
    try {
      const epoch = this.captureAuthorityEpoch(sessionId);
      const result = await this.invoke(device, 'maker:input:get-projection', this.inputProjectionQueryArgs(device, sessionId));
      if (!active()) return 'stale';
      const fresh = parseInputProjection(result, sessionId);
      if (fresh.sessionId !== sessionId || !this.applyProjectionIfCurrent(sessionId, fresh, epoch, device)) return 'verify';
      if (!fresh.restoredQuestionClientIds?.includes(id) || !Array.isArray(recordOrEmpty(result)['restoredQuestionClientIds'])) {
        this.finishRestored(device, sessionId, id);
        this.notify();
        return 'stale';
      }
      const document = new SerializedComposerDocument();
      document.text = display;
      const item = this.buildQueuedMessage(session, document, [], [], replyId, false);
      item.raw['text'] = text;
      const check = (): void => {
        if (!active()) throw new DlError('CANCELLED', 'Question no longer active', false);
      };
      const options: Record<string, Object> = { 'restoredQuestion': true };
      sending = true;
      let steered = false;
      if (running && !fresh.queuePaused) {
        options['touchUserSend'] = true;
        const reply = await this.invoke(device, 'maker:input:steer', [sessionId, item.raw, options], check);
        if (typeof reply !== 'boolean') throw new Error('UNCONFIRMED');
        steered = reply;
      }
      if (!steered) {
        if (!active()) return 'stale';
        const enqueue: Record<string, Object> = { 'restoredQuestion': true, 'sendAtMs': Date.now() };
        const expected = this.captureAuthorityEpoch(sessionId);
        const value = await this.invoke(device, 'maker:input:enqueue', [sessionId, item.raw, enqueue], check);
        if (generation !== this.usageLimitScopeGeneration) return 'stale';
        const projection = parseInputProjection(value, sessionId);
        const applied = this.applyProjectionIfCurrent(sessionId, projection, expected, device);
        if (applied && fresh.queuePaused && projection.queuePaused && !isExecutionPaused(projection)) {
          const resume = new InputQueueResumeOptions();
          resume.resumeExecution = false;
          const before = this.captureAuthorityEpoch(sessionId);
          const resumed = await this.invoke(device, 'maker:input:resume', [sessionId, resume]).catch(() => undefined);
          if (resumed && generation === this.usageLimitScopeGeneration) this.applyProjectionResultIfCurrent(sessionId, resumed, before, '', device);
        }
      }
      if (generation === this.usageLimitScopeGeneration) {
        this.finishRestored(device, sessionId, id);
        this.notify();
      }
      return 'sent';
    } catch (error) {
      if (!active()) return 'stale';
      if (!sending) return 'verify';
      if (isRestoredQuestionAlreadyAnswered(error)) {
        this.finishRestored(device, sessionId, id);
        return 'stale';
      }
      if (/^(?:\[IPC_ERROR\] )?\[(PRECONDITION_FAILED|PERMISSION_DENIED|ACCESS_REVOKED|INVALID_PARAMS|BAD_REQUEST|NOT_FOUND|CHANNEL_NOT_ALLOWED|VERSION_MISMATCH|PAYLOAD_TOO_LARGE|RATE_LIMITED|AUTH_EXPIRED|REMOTE_DISABLED)\]/.test(safeErrorMessage(error))) return 'refused';
      return isSafeUnsentDlError(error) ? 'refused' : 'unconfirmed';
    } finally {
      if (generation === this.usageLimitScopeGeneration) this.restoredSubmitting.delete(key);
    }
  }

  async enqueueText(
    deviceId: string,
    session: RemoteSession,
    text: string,
    images: RemoteImageRef[],
    stableClientId: string = '',
  ): Promise<string> {
    const serialized = new SerializedComposerDocument();
    serialized.text = text.trim();
    return this.enqueueDocument(deviceId, session, serialized, images, [], stableClientId);
  }

  /** Composer 清空前同步取得本机所有权；失败时页面仍保留输入与附件。 */
  private finishedCreations: Map<string, string> = new Map();

  creationRecords(): PersistedInput[] {
    return this.persistentOutbox.creationRecords().filter((row: PersistedInput): boolean =>
      !this.finishedCreations.has(inputQueueScopeKey(row.deviceId, row.sessionId)));
  }

  releaseFinishedCreation(deviceId: string, sessionId: string, clientId: string): void {
    this.finishedCreations.set(inputQueueScopeKey(deviceId, sessionId), clientId);
    this.pruneFinishedCreation(deviceId, sessionId);
  }

  private pruneFinishedCreation(deviceId: string, sessionId: string): void {
    const scope = inputQueueScopeKey(deviceId, sessionId);
    const clientId = this.finishedCreations.get(scope);
    if (clientId === undefined || this.outbox(deviceId).forSession(deviceId, sessionId)
      .some((row: PersistedInput): boolean => row.deferredOrdinal > 0)) return;
    this.releaseCreation(deviceId, sessionId, clientId);
    this.finishedCreations.delete(scope);
  }

  creationSendTime(deviceId: string, sessionId: string, clientId: string): number {
    const outbox = this.outbox(deviceId);
    const time = outbox.sendTime(deviceId, sessionId, clientId);
    const row = this.creationRecord(deviceId, sessionId, clientId);
    if (row && !row.sendAtMs) outbox.put(deviceId, sessionId, row.item, row.sendStarted, false, row.creation, false, time);
    return time;
  }

  creationRecord(deviceId: string, sessionId: string, clientId: string): PersistedInput | undefined {
    return this.outbox(deviceId).forSession(deviceId, sessionId).find((row: PersistedInput): boolean =>
      row.item['clientId'] === clientId && row.creation.length > 0);
  }

  updateCreation(deviceId: string, sessionId: string, clientId: string, creation: string): void {
    const row = this.creationRecord(deviceId, sessionId, clientId);
    if (row === undefined) throw new Error('NEW_SESSION_RESERVATION_MISSING');
    this.outbox(deviceId).put(deviceId, sessionId, row.item, row.sendStarted, false, creation);
  }

  acceptAtomicCreation(deviceId: string, sessionId: string, clientId: string, projection: Object | undefined,
    expectedEpoch: number): void {
    this.acceptCreationFirst(deviceId, sessionId, clientId);
    this.failedByClientId.delete(clientId);
    this.applyProjectionResultIfCurrent(sessionId, projection, expectedEpoch, clientId, deviceId);
    this.notify();
  }

  acceptCreationFirst(deviceId: string, sessionId: string, clientId: string): void {
    this.outbox(deviceId).acceptCreationFirst(deviceId, sessionId, clientId);
  }

  releaseCreation(deviceId: string, sessionId: string, clientId: string): void {
    this.outbox(deviceId).remove(deviceId, sessionId, clientId, true);
  }

  hasStartedCreationFollowers(deviceId: string, sessionId: string): boolean {
    return this.outbox(deviceId).forSession(deviceId, sessionId).some((row: PersistedInput): boolean =>
      row.deferredOrdinal > 0 && row.sendStarted);
  }

  restoreCreationFollowers(deviceId: string, sessionId: string): void {
    const rows = this.outbox(deviceId).forSession(deviceId, sessionId).filter((row: PersistedInput): boolean =>
      row.deferredOrdinal > 0);
    this.rememberSessionDevice(deviceId, sessionId);
    this.recoveredInputs(deviceId, sessionId);
    const waiting: QueuedInputItem[] = [];
    for (const row of rows) {
      const item = parseQueuedInputItem(row.item);
      if (item !== null) waiting.push(item);
    }
    if (waiting.length > 0) this.deferredBySession.set(sessionId, waiting);
  }

  reserveDocument(deviceId: string, session: RemoteSession, serialized: SerializedComposerDocument,
    images: RemoteImageRef[], files: RemoteSerializedAttachment[], stableClientId: string = '', creation: string = ''): string {
    if (this.taskMoveBlocked(deviceId, session.id) || taskMoveReadOnly(session)) return '';
    const item = this.buildQueuedMessage(session, serialized, images, files, stableClientId);
    this.outbox(deviceId).put(deviceId, session.id, item.raw, false, false, creation);
    this.noteLocalSend(item.clientId);
    return item.clientId;
  }

  /** Replace local attachment previews on disk before the creation pipeline can dispatch. */
  updateReservedAttachments(deviceId: string, sessionId: string, clientId: string,
    images: RemoteImageRef[], files: RemoteSerializedAttachment[], transferIds?: string[]): void {
    const outbox = this.outbox(deviceId);
    const record = outbox.forSession(deviceId, sessionId).find((row): boolean => row.item['clientId'] === clientId);
    if (record === undefined) return;
    if (record.sendStarted) throw new Error('INPUT_RESERVATION_DISPATCH_UNKNOWN');
    const raw: Record<string, Object> = {};
    for (const key of Object.keys(record.item)) if (key !== 'pendingUpload' && key !== 'uploadIds') raw[key] = record.item[key];
    if (transferIds) {
      raw['uploadIds'] = transferIds;
      if (!record.creation) raw['pendingUpload'] = true;
    }
    const persisted = recordOrEmpty(JSON.parse(readStr(raw, 'persistedContent')) as Object);
    const chat: Record<string, Object> = {};
    const previousChat = readObj(raw, 'chatMessage');
    for (const key of Object.keys(previousChat)) chat[key] = previousChat[key];
    this.writeQueuedAttachments(raw, chat, persisted, clientId, images, files);
    raw['chatMessage'] = chat;
    raw['persistedContent'] = JSON.stringify(persisted);
    outbox.put(deviceId, sessionId, raw, false);
    const connectionWaiting = this.connectionWaitingBySession.get(sessionId);
    if (connectionWaiting) {
      const next = parseQueuedInputItem(raw);
      if (next !== null) this.replaceConnectionWaiting(sessionId, connectionWaiting.map(
        (item: QueuedInputItem): QueuedInputItem => item.clientId === clientId ? next : item));
    }
    const waiting = this.deferredBySession.get(sessionId);
    if (waiting) {
      const next = parseQueuedInputItem(raw);
      if (next !== null) this.deferredBySession.set(sessionId, waiting.map((item: QueuedInputItem): QueuedInputItem =>
        item.clientId === clientId ? next : item));
    }
  }

  private releaseUpload(clientId: string, discard: boolean): void {
    const batch = this.uploads.get(clientId);
    if (discard) {
      if (batch) void batch.discardUploads(this.attachmentAccess).catch((): void => {});
      this.uploadFiles?.remove(clientId);
    } else batch?.cancel();
    this.uploads.delete(clientId);
    this.preparingUploads.delete(clientId);
  }

  discardReserved(deviceId: string, sessionId: string, clientId: string): void {
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    const record = this.outbox(deviceId).forSession(deviceId, sessionId).find((record): boolean => record.item['clientId'] === clientId);
    if (record?.sendStarted || this.enqueueingClientIds.has(clientId) || this.deferredDispatchClientIds.has(clientId)
      || (delivery !== undefined && (delivery.deviceId !== deviceId || delivery.sendingAttempts > 0 || delivery.hostObserved))) {
      throw new Error('INPUT_RESERVATION_DISPATCH_UNKNOWN');
    }
    const held = this.connectionEditLeases.has(clientId) || record?.item['pendingUpload'] === true;
    // Disk first: a failed deletion must leave all in-memory ownership intact.
    this.outbox(deviceId).removeReservedStrict(deviceId, sessionId, clientId);
    const batch = this.uploads.get(clientId);
    if (batch) void batch.discardUploads(this.attachmentAccess).catch((): void => {});
    this.uploads.delete(clientId);
    this.preparingUploads.delete(clientId);
    if (record?.item['pendingUpload'] === true) this.uploadFiles?.remove(clientId);
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return;
    this.deferredBySession.set(sessionId, (this.deferredBySession.get(sessionId) ?? []).filter((item: QueuedInputItem): boolean => item.clientId !== clientId));
    this.replaceConnectionWaiting(sessionId, (this.connectionWaitingBySession.get(sessionId) ?? []).filter((item: QueuedInputItem): boolean => item.clientId !== clientId));
    const projection = this.projections.get(sessionId);
    if (projection !== undefined) projection.pendingQueue = projection.pendingQueue.filter((item: QueuedInputItem): boolean => item.clientId !== clientId);
    this.localDeliveries.get(sessionId)?.delete(clientId);
    this.clearTransientClient(clientId); this.bumpAuthorityEpoch(sessionId); this.notify();
    if (record?.deferredOrdinal) void this.pumpDeferred(sessionId);
    if (held && this.client?.getStatus(deviceId) === 'online') void this.pumpConnectionWaiting(sessionId);
  }

  async enqueueDocument(
    deviceId: string,
    session: RemoteSession,
    serialized: SerializedComposerDocument,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
    stableClientId: string = '',
    planModeOverride: boolean | null = null,
  ): Promise<string> {
    this.rememberSessionDevice(deviceId, session.id);
    if (!this.sessionDeviceMatches(session.id, deviceId, true)) return '';
    if (this.taskMoveBlocked(deviceId, session.id) || taskMoveReadOnly(session)) return '';
    if (stableClientId.length > 0) {
      const waiting = this.connectionWaitingBySession.get(session.id);
      if (waiting?.some((item: QueuedInputItem): boolean => item.clientId === stableClientId)) return stableClientId;
      const existing = this.findItem(session.id, stableClientId, deviceId);
      if (existing !== null) {
        await this.retry(deviceId, session.id, stableClientId);
        return stableClientId;
      }
    }
    const item = this.buildQueuedMessage(
      session, serialized, images, files, stableClientId, planModeOverride);
    if (!this.hasPersistedDocument(deviceId, session.id, item.clientId)) this.noteLocalSend(item.clientId);
    this.outbox(deviceId).put(deviceId, session.id, item.raw, false);
    this.ownInputDelivery(deviceId, session.id, item.clientId);
    const delivery = this.localDeliveries.get(session.id)?.get(item.clientId);
    if (!this.canSendInputDelivery(deviceId, session.id, item.clientId)) return item.clientId;
    const remoteEvidenceAtRequestStart = this.captureRemoteEvidenceEpoch(session.id);
    const dispatchEpoch = this.captureDispatchEpoch(session.id);
    if (this.pausedDevices.has(deviceId) || this.client?.getStatus(deviceId) !== 'online'
      || (this.connectionWaitingBySession.get(session.id)?.length ?? 0) > 0
      || this.connectionPumps.has(session.id)) {
      this.parkForConnection(deviceId, session.id, item, session);
      return item.clientId;
    }
    const projection = this.getProjection(session.id, deviceId);
    projection.sessionId = session.id;
    projection.pendingQueue = projection.pendingQueue.concat([item]);
    this.bumpAuthorityEpoch(session.id);
    this.projections.set(session.id, projection);
    this.enqueueingClientIds.add(item.clientId);
    this.failedByClientId.delete(item.clientId);
    this.notify();

    const sendOptions: Record<string, Object> = {};
    sendOptions['sendAtMs'] = this.outbox(deviceId).sendTime(deviceId, session.id, item.clientId);
    try {
      const outbox = this.outbox(deviceId);
      const topic = outbox.topicBinding(deviceId, session.id, item.clientId);
      let marked = false;
      const markStarted = (): void => {
        if (marked) return;
        outbox.put(deviceId, session.id, item.raw, true, false, '', false, sendOptions['sendAtMs'] as number);
        marked = true;
      };
      if (!topic) markStarted();
      const expectedEpoch = this.captureAuthorityEpoch(session.id);
      const result = await this.invoke(deviceId, 'maker:input:enqueue', [session.id, item.raw, sendOptions], topic ? markStarted : undefined);
      if (!this.dispatchEpochIsCurrent(session.id, dispatchEpoch)) {
        this.releaseEnqueueingForItemIfCurrent(session.id, item);
        return item.clientId;
      }
      this.applyProjectionResultIfCurrent(
        session.id, result, expectedEpoch, item.clientId, deviceId);
      this.enqueueingClientIds.delete(item.clientId);
      this.failedByClientId.delete(item.clientId);
      this.outbox(deviceId).remove(deviceId, session.id, item.clientId);
      this.notify();
      this.emitInputAccepted(deviceId, session.id, item.clientId);
      return item.clientId;
    } catch (e) {
      if (!this.dispatchEpochIsCurrent(session.id, dispatchEpoch)) {
        this.requeueInterruptedTopic(deviceId, session.id, item, e, session);
        this.recoverInterruptedEnqueue(deviceId, session.id, item, delivery, e);
        return item.clientId;
      }
      if (e instanceof TopicValidationFailure && !e.retryable) {
        this.restoreFailedQueueItem(deviceId, session.id, item.clientId, e.message, item);
        throw e;
      }
      if (isSafeUnsentDlError(e)) {
        this.parkInterruptedSend(deviceId, session.id, item, delivery, session);
        return item.clientId;
      }
      if (e instanceof TopicValidationFailure) {
        this.removeLocalProjectionItem(deviceId, session.id, item.clientId);
        this.parkForConnection(deviceId, session.id, item, session);
        this.scheduleTopicRetry(deviceId, session.id, item.clientId);
        return item.clientId;
      }
      // NOT_CONNECTED 可能发生在 host 已接收之后；先权威对账再决定是否标失败。
      const applied = await this.refresh(deviceId, session.id, dispatchEpoch);
      if (!this.dispatchEpochIsCurrent(session.id, dispatchEpoch)) {
        this.recoverInterruptedEnqueue(deviceId, session.id, item, delivery, e);
        return item.clientId;
      }
      if ((applied && this.findItem(session.id, item.clientId, deviceId) !== null)
        || this.hasRemoteEvidenceSince(session.id, item.clientId, remoteEvidenceAtRequestStart)) {
        this.enqueueingClientIds.delete(item.clientId);
        this.failedByClientId.delete(item.clientId);
        this.notify();
        return item.clientId;
      }
      const message = safeErrorMessage(e);
      // 空权威投影会先把乐观项移到 settling；恢复失败入口前必须清掉同 id
      // 的 settling，否则 UI 会同时出现“同步中 + 发送失败”两张气泡。
      this.restoreFailedQueueItem(deviceId, session.id, item.clientId, message, item);
      this.noteUnconfirmedEnqueue(deviceId, session.id, item.clientId, delivery, e);
      throw new Error(message);
    }
  }

  maintenanceDraft(deviceId: string, sessionId: string, clientId: string): QueuedInputItem | null {
    if (!this.failedByClientId.get(clientId)?.startsWith('[PRECONDITION_FAILED] MAINTENANCE_RETRY:')
      || !this.canRetryInputDelivery(sessionId, clientId, deviceId)) return null;
    const record = this.outbox(deviceId).forSession(deviceId, sessionId).find((row: PersistedInput): boolean =>
      row.item['clientId'] === clientId);
    if (!record || record.sendStarted || record.creation || record.firstAccepted) return null;
    return this.findItem(sessionId, clientId, deviceId);
  }

  saveMaintenanceDraft(deviceId: string, sessionId: string, item: QueuedInputItem,
    serialized: SerializedComposerDocument): void {
    if (this.maintenanceDraft(deviceId, sessionId, item.clientId) !== item) throw new Error('OUTBOX_STALE_WRITE');
    if (!serialized.text.trim() && !item.images.length && !item.files.length) throw new Error('EMPTY_MESSAGE');
    const next = this.cloneItemWithDocument(item, serialized, item.images, item.files);
    next.raw['sessionRefs'] = extractMobileSessionReferences(serialized.text, this.referenceDevice,
      item.raw['sessionRefs'], item.raw['sessionRefDevices']);
    this.outbox(deviceId).put(deviceId, sessionId, next.raw, false);
    const projection = this.getProjection(sessionId, deviceId);
    projection.pendingQueue = projection.pendingQueue.map((row: QueuedInputItem): QueuedInputItem => row === item ? next : row);
    this.bumpAuthorityEpoch(sessionId);
    this.notify();
  }

  adoptUploads(deviceId: string, session: RemoteSession, serialized: SerializedComposerDocument,
    clientId: string, batch: NewSessionAttachments, deferred: boolean = false): void {
    this.rememberSessionDevice(deviceId, session.id);
    if (!this.sessionDeviceMatches(session.id, deviceId, true)) throw new Error('OUTBOX_STALE_WRITE');
    const item = this.buildQueuedMessage(session, serialized, batch.previewImages(), batch.previewFiles(), clientId);
    item.raw['pendingUpload'] = true;
    item.raw['uploadIds'] = batch.transferIds();
    this.outbox(deviceId).put(deviceId, session.id, item.raw, false, deferred);
    this.noteLocalSend(clientId);
    this.ownInputDelivery(deviceId, session.id, clientId);
    batch.claim();
    this.uploads.set(clientId, batch);
    if (deferred) this.deferredBySession.set(session.id, (this.deferredBySession.get(session.id) ?? []).concat([item]));
    else this.parkForConnection(deviceId, session.id, item, session);
    void this.prepareUpload(deviceId, session.id, clientId, batch).then((ready: boolean): void => {
      if (!ready) return;
      if (deferred) void this.pumpDeferred(session.id);
      else if (this.client?.getStatus(deviceId) === 'online') void this.pumpConnectionWaiting(session.id);
    });
  }

  private async prepareUpload(deviceId: string, sessionId: string, clientId: string,
    batch: NewSessionAttachments): Promise<boolean> {
    const scope = this.usageLimitScopeGeneration;
    const account = this.creationAccountId;
    const current = (): boolean => scope === this.usageLimitScopeGeneration && account === this.creationAccountId
      && this.uploads.get(clientId) === batch && this.hasPersistedDocument(deviceId, sessionId, clientId)
      && this.sessionDeviceMatches(sessionId, deviceId, true);
    this.preparingUploads.add(clientId);
    this.failedByClientId.delete(clientId);
    this.notify();
    try {
      await batch.prepare(current, this.attachmentAccess, (): void => {
        this.updateReservedAttachments(deviceId, sessionId, clientId, batch.previewImages(), batch.previewFiles(), batch.transferIds());
      });
      if (!current()) return false;
      this.updateReservedAttachments(deviceId, sessionId, clientId, batch.previewImages(), batch.previewFiles());
      this.uploads.delete(clientId);
      try { this.uploadFiles?.remove(clientId); } catch (_) {}
      return true;
    } catch (_) {
      if (current()) this.failedByClientId.set(clientId, '附件上传失败，请重试或移除');
      return false;
    } finally {
      this.preparingUploads.delete(clientId);
      this.notify();
    }
  }

  private noteUnconfirmedEnqueue(deviceId: string, sessionId: string, clientId: string,
    delivery: LocalInputDelivery | undefined, error: Object): boolean {
    if (delivery === undefined || delivery.deviceId !== deviceId || !delivery.durableSendAttempt
      || this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
      || this.sessionDevices.get(sessionId) !== deviceId || this.taskMoveBlocked(deviceId, sessionId)
      || delivery.hostObserved || delivery.historyConfirmed || delivery.cancelled || delivery.state !== 'unknown'
      || !(error instanceof DlError) || !error.inFlight || taskReadFailure(error) !== 'replay') return false;
    if (delivery.autoRetryUntil === 0) delivery.autoRetryUntil = Date.now() + 5 * 60_000;
    const dispatch = this.captureDispatchEpoch(sessionId);
    this.readRetries.schedule(sessionId, (): boolean =>
      this.client?.getStatus(deviceId) === 'online' && this.dispatchEpochIsCurrent(sessionId, dispatch)
      && this.localDeliveries.get(sessionId)?.get(clientId) === delivery
      && !delivery.hostObserved && !delivery.cancelled && delivery.autoRetryUntil > Date.now(),
      (): void => { void this.refreshThenPumpConnection(deviceId, sessionId); });
    return true;
  }

  private parkInterruptedSend(deviceId: string, sessionId: string, item: QueuedInputItem,
    delivery: LocalInputDelivery | undefined, session?: RemoteSession): void {
    if (!delivery || this.localDeliveries.get(sessionId)?.get(item.clientId) !== delivery
      || this.sessionDevices.get(sessionId) !== deviceId || delivery.cancelled || delivery.hostObserved
      || delivery.state !== 'unknown' || this.taskMoveBlocked(deviceId, sessionId)) return;
    this.removeLocalProjectionItem(deviceId, sessionId, item.clientId);
    this.deferredDispatchClientIds.delete(item.clientId);
    this.outbox(deviceId).put(deviceId, sessionId, item.raw, false, false, '', false, 0, 'waiting');
    delivery.connectionRecovery = 'waiting';
    delivery.locallyProvenUnsent = false;
    delivery.versionKnown = true;
    delivery.hostConfirmedAbsent = false;
    this.parkForConnection(deviceId, sessionId, item, session);
  }

  private async legacyHistoryMissing(deviceId: string, sessionId: string, delivery: LocalInputDelivery): Promise<boolean> {
    const epoch = this.captureDispatchEpoch(sessionId);
    const connection = this.client?.connectionIdentity(deviceId);
    const clientId = delivery.clientId;
    const token = delivery.attemptToken;
    const current = (): boolean => this.dispatchEpochIsCurrent(sessionId, epoch)
      && this.client?.connectionIdentity(deviceId) === connection && this.client?.getStatus(deviceId) === 'online'
      && this.localDeliveries.get(sessionId)?.get(clientId) === delivery && delivery.attemptToken === token
      && !delivery.cancelled && !delivery.hostObserved && !this.enqueueingClientIds.has(clientId)
      && !this.connectionEditLeases.has(clientId) && this.sessionDeviceMatches(sessionId, deviceId);
    const radius: Record<string, Object> = { 'radius': 1 };
    let rows: Object | undefined;
    try {
      rows = await this.invoke(deviceId, 'local-db:messages:around-client-id', [sessionId, clientId, radius], (): void => {
        if (!current()) throw new DlError('CANCELLED', 'Input history scope changed', false);
      });
    } catch (error) {
      if (!current()) return false;
      const message = safeErrorMessage(error);
      if (message === '[IPC_ERROR] [NOT_FOUND] Message 不存在' || message === '[NOT_FOUND] [NOT_FOUND] Message 不存在'
        || message === '[NOT_FOUND] Message 不存在') return true;
      if (!(error instanceof DlError && error.code === 'CHANNEL_NOT_ALLOWED')
        && !message.startsWith('[CHANNEL_NOT_ALLOWED]')) return false;
      const refreshed = await this.refreshSettlingHistory?.(deviceId, sessionId);
      return refreshed === true && current() && delivery.connectionRecovery === 'waiting';
    }
    if (!current() || !Array.isArray(rows)) return false;
    if ((rows as Object[]).some((row: Object): boolean => {
      const value = recordOrEmpty(row);
      return value['role'] === 'user' && value['sessionId'] === sessionId && value['clientId'] === clientId;
    })) {
      this.setDeliveredClientIds(sessionId, new Set<string>([clientId]), deviceId);
      void this.refreshSettlingHistory?.(deviceId, sessionId);
    }
    return false;
  }

  private recoverInterruptedEnqueue(deviceId: string, sessionId: string, item: QueuedInputItem,
    delivery: LocalInputDelivery | undefined, error: Object, wasWaiting: boolean = false): void {
    if (isSafeUnsentDlError(error) || (error instanceof DlError && error.code === 'CANCELLED' && !error.inFlight
      && !this.outbox(deviceId).topicBinding(deviceId, sessionId, item.clientId))) {
      this.parkInterruptedSend(deviceId, sessionId, item, delivery);
      if (this.connectionWaitingBySession.get(sessionId)?.some((row: QueuedInputItem): boolean => row.clientId === item.clientId)) {
        if (!this.pausedDevices.has(deviceId) && this.client?.getStatus(deviceId) === 'online') {
          void this.refreshThenPumpConnection(deviceId, sessionId);
        }
        return;
      }
    }
    if (this.noteUnconfirmedEnqueue(deviceId, sessionId, item.clientId, delivery, error)
      || (error instanceof DlError && error.inFlight && delivery !== undefined && !delivery.durableSendAttempt
        && this.localDeliveries.get(sessionId)?.get(item.clientId) === delivery && !delivery.hostObserved
        && !delivery.cancelled && delivery.state === 'unknown')) {
      if (wasWaiting) this.consumeConnectionWaitingHead(sessionId, item.clientId);
      this.restoreFailedQueueItem(deviceId, sessionId, item.clientId, safeErrorMessage(error), item, true);
      return;
    }
    this.releaseEnqueueingForItemIfCurrent(sessionId, item);
  }

  async retryDeliveryWithCheck(deviceId: string, sessionId: string, clientId: string): Promise<boolean> {
    if (this.enqueueingClientIds.has(clientId)) return false;
    this.recoveredInputs(deviceId, sessionId);
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (delivery === undefined || delivery.deviceId !== deviceId) return false;
    const legacy = delivery.connectionRecovery === 'unconfirmed';
    const token = delivery.attemptToken;
    const epoch = this.captureDispatchEpoch(sessionId);
    const connection = this.client?.connectionIdentity(deviceId);
    if (legacy && !await this.legacyHistoryMissing(deviceId, sessionId, delivery)) return false;
    if (!await this.refresh(deviceId, sessionId, epoch)) return false;
    if (this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
      || !this.dispatchEpochIsCurrent(sessionId, epoch) || connection !== this.client?.connectionIdentity(deviceId)) return false;
    if (!this.supportsDeliveryCheckAndRetry(deviceId, sessionId)) {
      if (!legacy || !connection || delivery.hostObserved || delivery.cancelled || token !== delivery.attemptToken
        || this.enqueueingClientIds.has(clientId) || !this.getProjection(sessionId, deviceId).legacyMisses.has(clientId)) return false;
      delivery.hostConfirmedAbsent = true;
      delivery.absenceConnection = connection;
    }
    if (this.enqueueingClientIds.has(clientId) || !this.canSendInputDelivery(deviceId, sessionId, clientId)) return false;
    await this.retry(deviceId, sessionId, clientId, 0, legacy);
    return true;
  }

  async retry(deviceId: string, sessionId: string, clientId: string, autoRetryUntil: number = 0,
    historyChecked: boolean = false): Promise<void> {
    if (this.preparingUploads.has(clientId)) return;
    const pending = this.outbox(deviceId).forSession(deviceId, sessionId)
      .find((row: PersistedInput): boolean => row.item['clientId'] === clientId && row.item['pendingUpload'] === true);
    if (pending) {
      const preview = parseQueuedInputItem(pending.item);
      if (!preview || !this.sessionDeviceMatches(sessionId, deviceId)) return;
      const batch = this.uploads.get(clientId) ?? NewSessionAttachments.fromCreationPreview(deviceId, preview.images, preview.files);
      batch.restoreTransferIds(pending.item['uploadIds']);
      this.uploads.set(clientId, batch);
      if (!await this.prepareUpload(deviceId, sessionId, clientId, batch) || !this.hasPersistedDocument(deviceId, sessionId, clientId)) return;
      if (this.connectionWaitingBySession.get(sessionId)?.some((row: QueuedInputItem): boolean => row.clientId === clientId)) {
        await this.pumpConnectionWaiting(sessionId);
        return;
      }
    }
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    if (this.deferredBySession.get(sessionId)?.some((row: QueuedInputItem): boolean => row.clientId === clientId)) {
      await this.pumpDeferred(sessionId);
      return;
    }
    this.recoveredInputs(deviceId, sessionId);
    if (!historyChecked && this.localDeliveries.get(sessionId)?.get(clientId)?.connectionRecovery === 'unconfirmed') return;
    if (!this.canSendInputDelivery(deviceId, sessionId, clientId)) return;
    let item = this.findItem(sessionId, clientId, deviceId);
    if (item === null) {
      const recovered = this.recoveredInputs(deviceId, sessionId)
        .find((candidate: QueuedInputItem) => candidate.clientId === clientId);
      if (recovered !== undefined) {
        item = recovered;
        const projection = this.getProjection(sessionId, deviceId);
        projection.sessionId = sessionId;
        projection.pendingQueue = projection.pendingQueue.concat([recovered]);
        this.projections.set(sessionId, projection);
        this.bumpAuthorityEpoch(sessionId);
      }
    }
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (item === null && delivery?.deviceId === deviceId
      && (delivery.locallyProvenUnsent || delivery.hostConfirmedAbsent)) {
      const settling = this.settlingBySession.get(sessionId) ?? [];
      item = settling.find((candidate: QueuedInputItem) => candidate.clientId === clientId) ?? null;
      if (item !== null) {
        const remaining = settling.filter((candidate: QueuedInputItem) => candidate.clientId !== clientId);
        if (remaining.length > 0) this.settlingBySession.set(sessionId, remaining);
        else this.settlingBySession.delete(sessionId);
        this.clearSettlingClock(clientId);
        const projection = this.getProjection(sessionId, deviceId);
        projection.sessionId = sessionId;
        projection.pendingQueue = projection.pendingQueue.concat([item]);
        this.projections.set(sessionId, projection);
        this.bumpAuthorityEpoch(sessionId);
      }
    }
    if (item === null || this.enqueueingClientIds.has(clientId)) return;
    if (autoRetryUntil > 0 && (!delivery?.hostConfirmedAbsent || Date.now() >= autoRetryUntil)) return;
    const rawInput = item.raw;
    const resendConnection = delivery?.hostConfirmedAbsent ? delivery.absenceConnection : undefined;
    const resendToken = delivery?.attemptToken ?? 0;
    this.enqueueingClientIds.add(clientId);
    this.failedByClientId.delete(clientId);
    const remoteEvidenceAtRequestStart = this.captureRemoteEvidenceEpoch(sessionId);
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const deferredDispatch = this.deferredDispatchClientIds.has(clientId);
    this.notify();
    const sendOptions: Record<string, Object> = {};
    sendOptions['sendAtMs'] = this.outbox(deviceId).sendTime(deviceId, sessionId, clientId);
    try {
      const durable = this.creationRecord(deviceId, sessionId, clientId);
      const beforeSend = resendConnection !== undefined || durable !== undefined
        || !!this.outbox(deviceId).topicBinding(deviceId, sessionId, clientId);
      if (!beforeSend) this.outbox(deviceId).put(deviceId, sessionId, rawInput, true, false, '', false, sendOptions['sendAtMs'] as number);
      const expectedEpoch = this.captureAuthorityEpoch(sessionId);
      let marked = false;
      const markStarted = !beforeSend ? undefined : (): void => {
        if (resendConnection !== undefined && (delivery === undefined
          || this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
          || this.client?.getStatus(deviceId) !== 'online'
          || this.client?.connectionIdentity(deviceId) !== resendConnection
          || delivery.attemptToken !== resendToken + 1
          || readStr(rawInput, 'clientId') !== clientId
          || delivery.state !== 'unknown' || delivery.historyConfirmed || delivery.hostObserved || delivery.cancelled
          || (!historyChecked && !this.supportsDeliveryCheckAndRetry(deviceId, sessionId))
          || (autoRetryUntil > 0 && Date.now() >= autoRetryUntil))) {
          throw new DlError('CANCELLED', 'Input delivery confirmation changed', false);
        }
        if (marked) return;
        this.outbox(deviceId).put(deviceId, sessionId, rawInput, true, false, '', false, sendOptions['sendAtMs'] as number);
        marked = true;
      };
      const result = await this.invoke(deviceId, 'maker:input:enqueue', [sessionId, rawInput, sendOptions], markStarted);
      if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) {
        this.releaseEnqueueingForItemIfCurrent(sessionId, item);
        return;
      }
      this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, clientId, deviceId);
      this.enqueueingClientIds.delete(clientId);
      this.deferredDispatchClientIds.delete(clientId);
      this.outbox(deviceId).remove(deviceId, sessionId, clientId);
      this.notify();
      this.emitInputAccepted(deviceId, sessionId, clientId);
      void this.pumpDeferred(sessionId);
      void this.pumpConnectionWaiting(sessionId);
    } catch (e) {
      if (historyChecked && (isSafeUnsentDlError(e) || (e instanceof DlError && e.code === 'CANCELLED' && !e.inFlight))
        && delivery && !delivery.hostObserved && !delivery.cancelled
        && delivery.state === 'unknown' && this.localDeliveries.get(sessionId)?.get(clientId) === delivery
        && this.sessionDeviceMatches(sessionId, deviceId, true)) {
        this.removeLocalProjectionItem(deviceId, sessionId, clientId);
        this.outbox(deviceId).put(deviceId, sessionId, item.raw, false, false, '', false, 0, 'unconfirmed');
        delivery.connectionRecovery = 'unconfirmed';
        delivery.hostConfirmedAbsent = false;
        this.notify();
        return;
      }
      if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) {
        this.requeueInterruptedTopic(deviceId, sessionId, item, e);
        this.recoverInterruptedEnqueue(deviceId, sessionId, item, delivery, e);
        return;
      }
      if (deferredDispatch && !this.deferredDispatchClientIds.has(clientId)) {
        this.enqueueingClientIds.delete(clientId);
        this.failedByClientId.delete(clientId);
        this.notify();
        void this.pumpDeferred(sessionId);
        return;
      }
      if (e instanceof TopicValidationFailure && e.retryable) {
        this.deferredDispatchClientIds.delete(clientId);
        this.removeLocalProjectionItem(deviceId, sessionId, clientId);
        this.rememberSessionDevice(deviceId, sessionId);
        this.parkForConnection(deviceId, sessionId, item);
        this.scheduleTopicRetry(deviceId, sessionId, clientId);
        return;
      }
      if (!(e instanceof TopicValidationFailure) && !isSafeUnsentDlError(e)) {
        const applied = await this.refresh(deviceId, sessionId, dispatchEpoch);
        if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) {
          this.recoverInterruptedEnqueue(deviceId, sessionId, item, delivery, e);
          return;
        }
        if ((applied && this.findItem(sessionId, clientId, deviceId) !== null)
          || this.hasRemoteEvidenceSince(sessionId, clientId, remoteEvidenceAtRequestStart)) {
          this.enqueueingClientIds.delete(clientId);
          this.failedByClientId.delete(clientId);
          this.notify();
          void this.pumpDeferred(sessionId);
          void this.pumpConnectionWaiting(sessionId);
          return;
        }
      }
      const message = safeErrorMessage(e);
      const durable = this.creationRecord(deviceId, sessionId, clientId);
      if (durable !== undefined && isSafeUnsentDlError(e)) {
        this.outbox(deviceId).put(deviceId, sessionId, item.raw, false);
        this.restoreFailedQueueItem(deviceId, sessionId, clientId, message, item);
        if (e instanceof DlError) throw e;
      }
      this.restoreFailedQueueItem(deviceId, sessionId, clientId, message, item);
      this.noteUnconfirmedEnqueue(deviceId, sessionId, clientId, delivery, e);
      throw new Error(message);
    }
  }

  describePendingDeletion(deviceId: string, sessionId: string, clientId: string): PendingInputDeleteIntent | null {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return null;
    if (invokePhysicalPeerId(deviceId) !== deviceId && !this.isLocallyOwnedInput(deviceId, sessionId, clientId)) return null;
    const rows = this.getBubbles(sessionId, deviceId);
    const row = rows.find((bubble: PendingQueueBubble): boolean => bubble.clientId === clientId);
    if (row === undefined || row.phase === 'settling') return null;
    const record = this.outbox(deviceId).forSession(deviceId, sessionId)
      .find((entry: PersistedInput): boolean => entry.item['clientId'] === clientId);
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    const local = row.phase !== 'unsent' && record !== undefined && !record.sendStarted
      && !this.enqueueingClientIds.has(clientId) && !this.deferredDispatchClientIds.has(clientId)
      && !delivery?.hostObserved && !delivery?.sendingAttempts;
    if (!local && this.pausedDevices.has(deviceId)) return null;
    const intent = new PendingInputDeleteIntent();
    intent.deviceId = deviceId;
    intent.sessionId = sessionId;
    intent.clientId = clientId;
    intent.effect = local ? 'local' : 'host';
    intent.scopeGeneration = this.usageLimitScopeGeneration;
    return intent;
  }

  async confirmPendingDeletion(intent: PendingInputDeleteIntent, current: () => boolean): Promise<PendingInputDeleteResult> {
    const sameScope = (): boolean => current() && this.usageLimitScopeGeneration === intent.scopeGeneration;
    if (!sameScope()) return 'unavailable';
    const latest = this.describePendingDeletion(intent.deviceId, intent.sessionId, intent.clientId);
    if (latest === null) return 'unavailable';
    if (latest.effect !== intent.effect) return 'changed';
    const projection = this.getProjection(intent.sessionId, intent.deviceId);
    if (projection.queueAbortPending || hasBlockingQueueInteractionLock(projection)) return 'unavailable';
    if (latest.effect === 'local') {
      this.discardReserved(intent.deviceId, intent.sessionId, intent.clientId);
    } else {
      const retained = projection.unsentInputs.find((row: UnsentInput): boolean =>
        row.item.clientId === intent.clientId);
      if (retained !== undefined) {
        const submitted = await this.mutateUnsent(intent.deviceId, intent.sessionId, intent.clientId,
          retained.generation, 'delete', sameScope);
        return submitted ? 'submitted' : 'unavailable';
      }
      await this.remove(intent.deviceId, intent.sessionId, intent.clientId);
    }
    return 'submitted';
  }

  async remove(deviceId: string, sessionId: string, clientId: string): Promise<void> {
    if (this.getProjection(sessionId, deviceId).unsentInputs.some((row: UnsentInput): boolean =>
      row.item.clientId === clientId)) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (delivery?.deviceId === deviceId) delivery.cancelled = true;
    // 删除同时取消该任务上尚未完成的自动派发；旧 enqueue/pump 回包不得在删除后
    // 重新把同一条消息送到 Desktop。
    const dispatchEpoch = this.bumpDispatchEpoch(sessionId);
    const connectionWaiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    if (connectionWaiting.some((item: QueuedInputItem) => item.clientId === clientId)) {
      const next = connectionWaiting.filter((item: QueuedInputItem) => item.clientId !== clientId);
      const retrying = this.topicRetries.get(sessionId)?.clientId === clientId;
      this.replaceConnectionWaiting(sessionId, next);
      if (!this.enqueueingClientIds.has(clientId)) {
        this.outbox(deviceId).remove(deviceId, sessionId, clientId);
        this.clearTransientClient(clientId);
        this.notify();
        if (retrying && this.client?.getStatus(deviceId) === 'online') void this.pumpConnectionWaiting(sessionId);
        return;
      }
    }
    const deferred = this.deferredBySession.get(sessionId) ?? [];
    const deferredIndex = deferred.findIndex(
      (item: QueuedInputItem) => item.clientId === clientId);
    if (deferredIndex >= 0) {
      const next = deferred.filter((item: QueuedInputItem) => item.clientId !== clientId);
      if (next.length > 0) this.deferredBySession.set(sessionId, next);
      else this.deferredBySession.delete(sessionId);
      if ((next.length > 0) && this.deferredDispatchTargets.has(sessionId)) {
        this.deferredPumpRestartSessions.add(sessionId);
      }
      if (deferred[deferredIndex].raw['pendingUpload'] === true) this.releaseUpload(clientId, true);
      this.clearTransientClient(clientId);
      this.outbox(deviceId).remove(deviceId, sessionId, clientId);
      this.notify();
      void this.pumpDeferred(sessionId);
      return;
    }
    const projection = this.getProjection(sessionId, deviceId);
    const index = projection.pendingQueue.findIndex((item: QueuedInputItem) => item.clientId === clientId);
    const removed = index >= 0 ? projection.pendingQueue[index] : undefined;
    const removedFailure = this.failedByClientId.get(clientId) ?? '';
    this.bumpAuthorityEpoch(sessionId);
    this.locallyRemovedClientIds.add(clientId);
    this.uncertainRemovalClientIds.delete(clientId);
    if (index >= 0) projection.pendingQueue.splice(index, 1);
    if ((this.deferredBySession.get(sessionId)?.length ?? 0) > 0
      && this.deferredDispatchTargets.has(sessionId)) {
      // 该 projection 项可能正由 deferred pump 在途发送；删除会取消旧代次，
      // 但后续 outbox 仍应在旧 pump 退出后继续排队。
      this.deferredPumpRestartSessions.add(sessionId);
    }
    this.failedByClientId.delete(clientId);
    this.notify();
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    try {
      const result = await this.invoke(deviceId, 'maker:input:remove', [sessionId, clientId]);
      if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
      this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
      this.outbox(deviceId).remove(deviceId, sessionId, clientId);
      this.deferredDispatchClientIds.delete(clientId);
      this.notify();
      void this.pumpDeferred(sessionId);
      void this.pumpConnectionWaiting(sessionId);
    } catch (e) {
      if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
      if ((e instanceof DlError && e.code === 'NOT_FOUND')
        || (e instanceof Error && e.message.indexOf('[NOT_FOUND]') >= 0)) {
        this.outbox(deviceId).remove(deviceId, sessionId, clientId);
        this.clearTransientClient(clientId);
        this.notify();
        void this.pumpDeferred(sessionId);
        void this.pumpConnectionWaiting(sessionId);
        return;
      }
      // Desktop 可能已先 emit 删除后的 projection、仅 RPC ACK 丢失。先权威补拉，
      // 缺席即按成功收口；只有仍无法裁决时才把本地条目恢复为可操作状态。
      await this.refresh(deviceId, sessionId, dispatchEpoch);
      if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
      if (!this.locallyRemovedClientIds.has(clientId)
        && this.findItem(sessionId, clientId, deviceId) === null) {
        this.clearTransientClient(clientId);
        this.notify();
        void this.pumpDeferred(sessionId);
        void this.pumpConnectionWaiting(sessionId);
        return;
      }
      if (this.findItem(sessionId, clientId, deviceId) !== null) {
        if (delivery?.deviceId === deviceId) delivery.cancelled = false;
        this.locallyRemovedClientIds.delete(clientId);
        this.uncertainRemovalClientIds.delete(clientId);
      }
      if (removed !== undefined && this.findItem(sessionId, clientId, deviceId) === null) {
        const current = this.getProjection(sessionId, deviceId);
        this.bumpAuthorityEpoch(sessionId);
        current.pendingQueue.splice(Math.min(index, current.pendingQueue.length), 0, removed);
        this.projections.set(sessionId, current);
        this.uncertainRemovalClientIds.add(clientId);
        if (removedFailure.length > 0) this.failedByClientId.set(clientId, removedFailure);
      }
      this.notify();
      const message = safeErrorMessage(e);
      throw new Error(message);
    }
  }

  async move(
    deviceId: string,
    sessionId: string,
    clientId: string,
    targetIndex: number,
    anchor?: Record<string, Object>,
  ): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const args: Object[] = [sessionId, clientId, targetIndex];
    if (anchor) args.push(anchor);
    let result: Object | undefined;
    try {
      result = await this.invoke(deviceId, 'maker:input:move', args);
    } catch (error) {
      if (!anchor || !(error as Error).message.includes('QUEUE_MOVE_ANCHOR_STALE')) throw error as Error;
      await this.refresh(deviceId, sessionId, dispatchEpoch);
      return;
    }
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  private transientUnlock(error: Object): boolean {
    return error instanceof DlError && ['NOT_CONNECTED', 'LINK_NOT_OPEN', 'DEVICE_OFFLINE',
      'DEVICE_UNRESPONSIVE', 'INVOKE_TIMEOUT', 'BACKPRESSURE', 'SEND_FAILED'].includes(error.code);
  }

  private finishEditLock(device: string, session: string, lease: QueueEditLease): void {
    if (this.ownedEditLocks.delete(lease.editLockId)) this.outbox(device).removeEditLock(device, session, lease.editLockId);
  }

  private async retryUnlock(unlock: PendingUnlock): Promise<void> {
    const generation = this.client?.connectionIdentity(unlock.device);
    if (unlock.sending) { unlock.retryRequested = true; return; }
    if (!generation || unlock.generation === generation
      || !this.sessionDeviceMatches(unlock.session, unlock.device)) return;
    unlock.generation = generation;
    unlock.sending = true;
    try {
      await this.writeEditLock(unlock.device, unlock.session, unlock.client, false, unlock.lease);
      if (this.pendingUnlocks.delete(unlock)) this.finishEditLock(unlock.device, unlock.session, unlock.lease);
    } catch (error) {
      if (!this.transientUnlock(error) && this.pendingUnlocks.delete(unlock)) {
        this.finishEditLock(unlock.device, unlock.session, unlock.lease);
      }
    } finally {
      unlock.sending = false;
      if (unlock.retryRequested && this.pendingUnlocks.has(unlock)) {
        unlock.retryRequested = false;
        await this.retryUnlock(unlock);
      }
    }
  }

  editableConnectionInput(deviceId: string, sessionId: string, clientId: string): QueuedInputItem | undefined {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)
      || this.describePendingDeletion(deviceId, sessionId, clientId)?.effect !== 'local') return undefined;
    return this.connectionWaitingBySession.get(sessionId)?.find((item: QueuedInputItem): boolean =>
      item.clientId === clientId && item.raw['pendingUpload'] !== true);
  }

  async setEditLock(deviceId: string, sessionId: string, clientId: string, locked: boolean,
    lease: QueueEditLease): Promise<void> {
    if (locked && this.editableConnectionInput(deviceId, sessionId, clientId) !== undefined) {
      this.connectionEditLeases.set(clientId, lease);
      return;
    }
    if (!locked && this.connectionEditLeases.get(clientId) === lease) {
      this.connectionEditLeases.delete(clientId);
      if (this.client?.getStatus(deviceId) === 'online') {
        if (this.localDeliveries.get(sessionId)?.get(clientId)?.connectionRecovery === 'waiting') {
          void this.refreshThenPumpConnection(deviceId, sessionId);
        } else {
          void this.pumpConnectionWaiting(sessionId);
        }
      }
      return;
    }
    const scope = this.usageLimitScopeGeneration;
    if (locked) {
      this.outbox(deviceId).saveEditLock(deviceId, sessionId, clientId, lease.editLockId);
      this.ownedEditLocks.add(lease.editLockId);
    }
    try {
      await this.writeEditLock(deviceId, sessionId, clientId, locked, lease);
      if (!locked || !lease.acknowledged) this.finishEditLock(deviceId, sessionId, lease);
    } catch (error) {
      if (!this.transientUnlock(error)) this.finishEditLock(deviceId, sessionId, lease);
      if (locked || !this.ownedEditLocks.has(lease.editLockId) || scope !== this.usageLimitScopeGeneration || !this.transientUnlock(error)) {
        throw error instanceof Error ? error : new Error(safeErrorMessage(error));
      }
      const unlock = new PendingUnlock(deviceId, sessionId, clientId, lease);
      this.pendingUnlocks.add(unlock);
      void this.retryUnlock(unlock);
    }
  }

  private async writeEditLock(deviceId: string, sessionId: string, clientId: string, locked: boolean,
    lease: QueueEditLease): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) throw new DlError('DEVICE_OFFLINE', 'Device unavailable');
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const options: Record<string, Object> = { 'editLockId': lease.editLockId };
    const result = await this.invoke(deviceId, 'maker:input:set-edit-lock',
      [sessionId, clientId, locked, options]);
    if (locked) {
      const reply = recordOrEmpty(result);
      lease.acknowledged = reply['sessionId'] === sessionId && reply['editLockId'] === lease.editLockId;
    }
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async updateText(
    deviceId: string,
    sessionId: string,
    clientId: string,
    text: string,
  ): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const item = this.findItem(sessionId, clientId, deviceId);
    if (item === null) return;
    const next = this.cloneItemWithText(item, text);
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const result = await this.invoke(deviceId, 'maker:input:update-content',
      [sessionId, clientId, next.raw]);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async updateDocument(
    deviceId: string,
    sessionId: string,
    clientId: string,
    serialized: SerializedComposerDocument,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
  ): Promise<void> {
    const waiting = this.editableConnectionInput(deviceId, sessionId, clientId);
    if (waiting !== undefined) {
      const next = this.cloneItemWithDocument(waiting, serialized, images, files);
      const recovery = this.localDeliveries.get(sessionId)?.get(clientId)?.connectionRecovery ?? '';
      this.outbox(deviceId).put(deviceId, sessionId, next.raw, false, false, '', false, 0, recovery);
      this.replaceConnectionWaiting(sessionId, (this.connectionWaitingBySession.get(sessionId) ?? [])
        .map((item: QueuedInputItem): QueuedInputItem => item === waiting ? next : item));
      this.notify();
      return;
    }
    if (!this.sessionDeviceMatches(sessionId, deviceId)) throw new DlError('DEVICE_OFFLINE', 'Device unavailable');
    const item = this.findItem(sessionId, clientId, deviceId);
    if (item === null) throw new Error('Queued message is no longer pending');
    const next = this.cloneItemWithDocument(item, serialized, images, files);
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const result = await this.invoke(deviceId, 'maker:input:update-content',
      [sessionId, clientId, next.raw]);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async setHold(deviceId: string, sessionId: string, clientId: string, held: boolean): Promise<void> {
    const projection = this.getProjection(sessionId, deviceId);
    const item = projection.pendingQueue.find((row: QueuedInputItem): boolean => row.clientId === clientId);
    if (!projection.queueHoldPerMessage || !item || (item.raw['held'] === true) === held
      || projection.queueAbortPending || hasBlockingQueueInteractionLock(projection)
      || projection.steeringQueueClientIds.includes(clientId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const options: Record<string, Object> = { 'releaseClientId': clientId };
    const args: Object[] = held ? [sessionId, clientId] : JSON.parse(JSON.stringify([sessionId, null, options])) as Object[];
    const result = await this.invoke(deviceId, 'maker:input:set-hold', args);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async steer(deviceId: string, sessionId: string, clientId: string): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const item = this.findItem(sessionId, clientId, deviceId);
    if (item === null || item.raw['held'] === true) return;
    const projection = this.getProjection(sessionId, deviceId);
    if (projection.queueAbortPending || isExecutionPaused(projection) || hasBlockingQueueInteractionLock(projection)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const options: Record<string, Object> = {};
    options['removeFromQueue'] = true;
    options['touchUserSend'] = true;
    await this.invoke(deviceId, 'maker:input:steer', [sessionId, item.raw, options]);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    await this.refresh(deviceId, sessionId, dispatchEpoch);
  }

  stopOptions(deviceId: string, sessionId: string, session?: RemoteSession): Record<string, Object | null> {
    const boundary = this.getProjection(sessionId, deviceId).clearBoundaryMs;
    const cleared = Date.parse(session?.clearedAt ?? '');
    const options: Record<string, Object | null> = { 'keepQueue': true, 'pauseQueue': true };
    if (cleared >= 0) options['expectedClearBoundaryMs'] = Math.max(cleared, boundary ?? 0);
    else if (boundary !== undefined || session?.clearedAtKnownNull) options['expectedClearBoundaryMs'] = boundary ?? null;
    return options;
  }

  async stop(deviceId: string, sessionId: string,
    options: Record<string, Object | null> = this.stopOptions(deviceId, sessionId)): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const args: Object[] = [sessionId, options];
    // Stop 是终态写：先立新代次屏障，旧 refresh / 队列写即使先返回也不得覆盖它。
    const dispatchEpoch = this.bumpDispatchEpoch(sessionId);
    this.deferredPumpRestartSessions.delete(sessionId);
    const expectedEpoch = this.bumpAuthorityEpoch(sessionId);
    const result = await this.invoke(deviceId, 'maker:input:stop', args);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async resume(deviceId: string, sessionId: string): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const projection = this.getProjection(sessionId, deviceId);
    if (projection.queueAbortPending || hasBlockingQueueInteractionLock(projection)) return;
    const options = new InputQueueResumeOptions();
    const result = await this.invoke(deviceId, 'maker:input:resume', [sessionId, options]);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  /** Integrator supplies the owner scope predicate only when both capability declarations are enabled. */
  setUnsentScope(allowed: (deviceId: string) => boolean): void {
    this.unsentScope = allowed;
  }

  private unsentScope: (deviceId: string) => boolean = (_deviceId: string): boolean => false;

  private allowsUnsent(deviceId: string): boolean {
    return deviceId.length > 0 && this.unsentScope(deviceId);
  }

  private unsentOperations: Map<string, number> = new Map<string, number>();
  private nextUnsentOperation: number = 0;

  async mutateUnsent(deviceId: string, sessionId: string, clientId: string, generation: string,
    action: string, callerCurrent: () => boolean = (): boolean => true): Promise<boolean> {
    if (action !== 'retry' && action !== 'delete') return false;
    const valid = (): boolean => callerCurrent() && this.allowsUnsent(deviceId) && this.sessionDeviceMatches(sessionId, deviceId)
      && this.getProjection(sessionId, deviceId).unsentInputs.some((row: UnsentInput): boolean =>
        row.item.clientId === clientId && row.generation === generation);
    if (!valid()) return false;
    const scope = this.usageLimitScopeGeneration;
    const dispatch = this.captureDispatchEpoch(sessionId);
    const epoch = this.captureAuthorityEpoch(sessionId);
    const client = this.client;
    const connection = client?.connectionIdentity(deviceId);
    const current = (): boolean => scope === this.usageLimitScopeGeneration
      && this.dispatchEpochIsCurrent(sessionId, dispatch) && client === this.client
      && connection === client?.connectionIdentity(deviceId) && this.allowsUnsent(deviceId)
      && this.sessionDeviceMatches(sessionId, deviceId);
    const key = JSON.stringify([scope, deviceId, sessionId, clientId, generation, dispatch]);
    if (this.unsentOperations.has(key)) return false;
    const operation = ++this.nextUnsentOperation;
    this.unsentOperations.set(key, operation);
    let staleBeforeSend = false;
    const intent: Record<string, Object> = {};
    intent['action'] = action;
    intent['clientId'] = clientId;
    intent['generation'] = generation;
    const options: Record<string, Object> = {};
    options['unsentInput'] = intent;
    // Existing invoke API is Object[]; the protocol requires an actual null, not a queue ID.
    const args = JSON.parse(JSON.stringify([sessionId, null, options])) as Object[];
    const apply = (value: Object | undefined, expected: number): boolean => {
      const raw = recordOrEmpty(value);
      if (readStr(raw, 'sessionId') !== sessionId || !Array.isArray(raw['pendingQueue'])) return false;
      if (this.applyProjectionIfCurrent(sessionId, parseInputProjection(value, sessionId), expected, deviceId)) this.notify();
      return true;
    };
    try {
      try {
        const result = await this.invoke(deviceId, 'maker:input:remove', args, (): void => {
          if (!current() || !valid()) {
            staleBeforeSend = true;
            throw new DlError('CANCELLED', 'Unsent item changed', false);
          }
        });
        if (!current()) return false;
        if (apply(result, epoch)) return true;
      } catch (error) {
        if (staleBeforeSend || !current()) return false;
        const reason = safeErrorMessage(error);
        const refusalCode = error instanceof DlError ? error.code : '';
        if (isSafeUnsentDlError(error)
          || /^(ACCESS_REVOKED|REMOTE_DISABLED|PERMISSION_DENIED|CHANNEL_NOT_ALLOWED|INVALID_PARAMS|PRECONDITION_FAILED)$/.test(refusalCode) ||
          /\[(ACCESS_REVOKED|REMOTE_DISABLED|PERMISSION_DENIED|CHANNEL_NOT_ALLOWED|INVALID_PARAMS|PRECONDITION_FAILED)\]/.test(reason)) {
          throw new Error(reason);
        }
      }
      if (!current() || this.captureAuthorityEpoch(sessionId) !== epoch) return false;
      const snapshot = await this.invoke(deviceId, 'maker:input:get-projection',
        this.inputProjectionQueryArgs(deviceId, sessionId), (): void => {
          if (!current()) throw new DlError('CANCELLED', 'Unsent scope changed', false);
        });
      if (!current()) return false;
      if (!apply(snapshot, epoch)) throw new Error('INVALID_INPUT_PROJECTION');
      return true;
    } catch (error) {
      if (!current() || staleBeforeSend) return false;
      throw new Error(safeErrorMessage(error));
    } finally {
      if (this.unsentOperations.get(key) === operation) this.unsentOperations.delete(key);
    }
  }

  async retryLastError(deviceId: string, sessionId: string, expectedTailRecoveryId?: string | null,
    confirmedRecoveryClientId: string = ''): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const args: Object[] = [sessionId];
    if (expectedTailRecoveryId !== undefined || confirmedRecoveryClientId.length > 0) {
      const guard: Record<string, Object | null> = {};
      if (expectedTailRecoveryId !== undefined) guard['expectedTailRecoveryId'] = expectedTailRecoveryId || null;
      if (confirmedRecoveryClientId.length > 0) {
        guard['ownerConfirmed'] = true;
        guard['confirmedRecoveryClientId'] = confirmedRecoveryClientId;
      }
      args.push(guard);
    }
    const result = await this.invoke(deviceId, 'maker:input:retry-last-error', args);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async clearError(deviceId: string, sessionId: string, expectedTailRecoveryId?: string | null): Promise<void> {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const expectedEpoch = this.captureAuthorityEpoch(sessionId);
    const args: Object[] = [sessionId];
    if (expectedTailRecoveryId !== undefined) {
      const guard: Record<string, Object | null> = { 'expectedTailRecoveryId': expectedTailRecoveryId || null };
      args.push(guard);
    }
    const result = await this.invoke(deviceId, 'maker:input:clear-error', args);
    if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) return;
    this.applyProjectionResultIfCurrent(sessionId, result, expectedEpoch, '', deviceId);
    this.notify();
  }

  async cancelUsageLimitWait(deviceId: string, sessionId: string): Promise<void> {
    if (deviceId.length === 0 || sessionId.length === 0) return;
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return;
    this.rememberSessionDevice(deviceId, sessionId);
    const state = this.getUsageLimitWaitState(sessionId, deviceId);
    if (!state.canCancel) return;
    const operation = new UsageLimitWaitCancellation();
    operation.deviceId = deviceId;
    operation.connectionScope = this.usageLimitConnectionScope(deviceId);
    operation.dispatchEpoch = this.captureDispatchEpoch(sessionId);
    operation.authorityEpoch = this.captureAuthorityEpoch(sessionId);
    operation.resumeAt = state.resumeAt;
    this.usageLimitCancellations.set(sessionId, operation);
    this.notify();
    let cancelAccepted = false;
    try {
      const preSend = (): void => {
        if (!this.usageLimitCancellationIsCurrent(sessionId, operation)) {
          throw new DlError('CANCELLED', 'Usage limit cancellation scope changed', false);
        }
      };
      const result = await this.invoke(deviceId, 'maker:input:cancel-usage-limit-wait', [sessionId], preSend);
      if (!this.usageLimitCancellationIsCurrent(sessionId, operation)) return;
      if (result === false || (result !== undefined && result !== null && typeof result === 'object'
        && !Array.isArray(result) && (result as Record<string, Object>)['accepted'] === false)) {
        throw new Error('USAGE_LIMIT_CANCEL_REJECTED');
      }
      cancelAccepted = true;
      operation.authorityEpoch = this.captureAuthorityEpoch(sessionId);
      const snapshot = await this.invoke(deviceId, 'maker:input:get-projection',
        this.inputProjectionQueryArgs(deviceId, sessionId), preSend);
      if (!this.usageLimitCancellationIsCurrent(sessionId, operation)) return;
      if (snapshot === undefined || snapshot === null || typeof snapshot !== 'object'
        || Array.isArray(snapshot) || !Array.isArray((snapshot as Record<string, Object>)['pendingQueue'])) {
        throw new Error('INVALID_INPUT_PROJECTION');
      }
      const projection = parseInputProjection(snapshot, sessionId);
      if (projection.sessionId !== sessionId) throw new Error('INVALID_INPUT_PROJECTION');
      this.applyProjectionIfCurrent(sessionId, projection, operation.authorityEpoch, deviceId);
    } catch (error) {
      if (!this.usageLimitCancellationIsCurrent(sessionId, operation)) return;
      const message = safeErrorMessage(error);
      const capabilityError = error instanceof DlError ? error.code + ' ' + message : message;
      if (!cancelAccepted && usageLimitWaitCancelUnsupported(capabilityError)) {
        this.usageLimitCancelUnsupportedScopes.set(deviceId, operation.connectionScope);
      } else if (operation.authorityEpoch === this.captureAuthorityEpoch(sessionId)) {
        operation.error = message;
        if (error instanceof DlError) throw new DlError(error.code, error.message, error.inFlight);
        throw new Error(message);
      }
    } finally {
      if (this.usageLimitCancellations.get(sessionId) === operation) {
        operation.cancelling = false;
        this.notify();
      }
    }
  }

  private usageLimitConnectionScope(deviceId: string): string {
    return JSON.stringify([this.usageLimitScopeGeneration, deviceId,
      this.client?.connectionIdentity(deviceId) ?? '']);
  }

  private usageLimitCancellationIsCurrent(sessionId: string, operation: UsageLimitWaitCancellation): boolean {
    return this.usageLimitCancellations.get(sessionId) === operation
      && this.usageLimitConnectionScope(operation.deviceId) === operation.connectionScope
      && this.dispatchEpochIsCurrent(sessionId, operation.dispatchEpoch)
      && this.sessionDeviceMatches(sessionId, operation.deviceId);
  }

  private applyProjectionResultIfCurrent(
    sessionId: string,
    result: Object | undefined,
    expectedEpoch: number,
    acceptedClientId: string = '',
    deviceId: string = '',
  ): boolean {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return false;
    if (result === undefined || typeof result !== 'object' || Array.isArray(result)) return false;
    const projection = parseInputProjection(result, sessionId);
    const accepted = this.applyProjectionIfCurrent(sessionId, projection, expectedEpoch, deviceId);
    if (!accepted && acceptedClientId.length > 0) {
      // 回包本身仍是远端已处理的证据，但不能越过更新的投影覆盖本地状态。
      this.recordRemoteEvidence(sessionId, [acceptedClientId], false);
    }
    return accepted;
  }

  private applyProjectionIfCurrent(
    sessionId: string,
    projection: InputProjectionState,
    expectedEpoch: number,
    deviceId: string = '',
  ): boolean {
    if (!this.sessionDeviceMatches(sessionId, deviceId)) return false;
    if (this.captureAuthorityEpoch(sessionId) !== expectedEpoch) return false;
    this.bumpAuthorityEpoch(sessionId);
    this.applyProjectionState(sessionId, projection, deviceId);
    return true;
  }

  private bumpAuthorityEpoch(sessionId: string): number {
    const next = ++this.nextAuthorityEpoch;
    this.authorityEpochs.set(sessionId, next);
    return next;
  }

  private bumpDispatchEpoch(sessionId: string): number {
    const next = ++this.nextDispatchEpoch;
    this.dispatchEpochs.set(sessionId, next);
    return next;
  }

  private captureDispatchEpoch(sessionId: string): number {
    return this.dispatchEpochs.get(sessionId) ?? this.dispatchEpochFloor;
  }

  private dispatchEpochIsCurrent(sessionId: string, expectedEpoch: number): boolean {
    return this.captureDispatchEpoch(sessionId) === expectedEpoch;
  }

  captureRemoteEvidenceEpoch(sessionId: string): number {
    return this.remoteEvidenceEpochs.get(sessionId) ?? this.remoteEvidenceEpochFloor;
  }

  hasRemoteEvidenceSince(sessionId: string, clientId: string, expectedEpoch: number): boolean {
    if (clientId.length === 0) return false;
    const evidence = this.remoteEvidenceBySession.get(sessionId)?.get(clientId) ?? 0;
    return Math.abs(evidence) > expectedEpoch;
  }

  private recordRemoteEvidence(
    sessionId: string,
    clientIds: string[],
    settled: boolean,
  ): void {
    const epoch = ++this.nextRemoteEvidenceEpoch;
    this.remoteEvidenceEpochs.set(sessionId, epoch);
    let evidence = this.remoteEvidenceBySession.get(sessionId);
    if (evidence === undefined) {
      evidence = new Map<string, number>();
      this.remoteEvidenceBySession.set(sessionId, evidence);
    }
    for (let i = 0; i < clientIds.length; i++) {
      if (clientIds[i].length === 0) continue;
      const alreadySettled = (evidence.get(clientIds[i]) ?? 0) < 0;
      const delivery = this.localDeliveries.get(sessionId)?.get(clientIds[i]);
      if (delivery !== undefined) {
        delivery.locallyProvenUnsent = false;
        delivery.hostObserved = true;
        if (settled || alreadySettled) delivery.historyConfirmed = true;
      }
      evidence.delete(clientIds[i]);
      evidence.set(clientIds[i], settled || alreadySettled ? -epoch : epoch);
    }
    while (evidence.size > REMOTE_EVIDENCE_LIMIT) {
      let oldest = '';
      evidence.forEach((_value: number, key: string) => {
        if (oldest.length === 0) oldest = key;
      });
      if (oldest.length === 0) break;
      evidence.delete(oldest);
    }
    // Remote evidence also invalidates every in-flight local snapshot. This keeps the
    // single authority fence useful even when the evidence came from a message row
    // instead of an input projection.
    this.bumpAuthorityEpoch(sessionId);
  }

  private clearRemoteEvidence(sessionId: string): void {
    this.remoteEvidenceBySession.delete(sessionId);
    this.remoteEvidenceEpochs.delete(sessionId);
  }

  private sessionDeviceMatches(sessionId: string, deviceId: string, allowPaused: boolean = false): boolean {
    if (deviceId.length === 0) return true;
    if (this.unavailableDevices.has(deviceId) || (!allowPaused && this.pausedDevices.has(deviceId))) return false;
    const owner = this.sessionDevices.get(sessionId) ?? '';
    return owner.length === 0 || owner === deviceId;
  }

  private rememberSessionDevice(deviceId: string, sessionId: string): void {
    if (deviceId.length === 0 || sessionId.length === 0) return;
    if (this.unavailableDevices.has(deviceId)) return;
    const previousDeviceId = this.sessionDevices.get(sessionId) ?? '';
    if (previousDeviceId.length > 0 && previousDeviceId !== deviceId) {
      this.localDeliveries.delete(sessionId);
      // Input projection 同样只有一个当前页面 lease；切换设备前清掉旧桌面的
      // pending、失败、待派发与代次状态，避免同名任务把旧队列带到新桌面。
      this.dropProjection(sessionId);
      this.clearConnectionWaiting(sessionId);
      const active = this.activeTargets.get(sessionId);
      if (active !== undefined && active.deviceId !== deviceId) {
        this.activeTargets.delete(sessionId);
      }
      this.bumpAuthorityEpoch(sessionId);
      this.bumpDispatchEpoch(sessionId);
    }
    this.sessionDevices.set(sessionId, deviceId);
  }

  private dropProjection(sessionId: string): void {
    this.hostQueues.delete(sessionId);
    this.usageLimitCancellations.delete(sessionId);
    const projection = this.projections.get(sessionId);
    if (projection !== undefined) {
      for (let i = 0; i < projection.pendingQueue.length; i++) {
        this.clearTransientClient(projection.pendingQueue[i].clientId);
      }
    }
    const settling = this.settlingBySession.get(sessionId) ?? [];
    for (let i = 0; i < settling.length; i++) {
      this.clearSettlingClock(settling[i].clientId);
      this.clearTransientClient(settling[i].clientId);
    }
    this.projections.delete(sessionId);
    this.settlingBySession.delete(sessionId);
    const deferred = this.deferredBySession.get(sessionId) ?? [];
    for (let i = 0; i < deferred.length; i++) {
      this.releaseUpload(deferred[i].clientId, false);
      this.clearTransientClient(deferred[i].clientId);
    }
    this.deferredBySession.delete(sessionId);
    this.deferredDispatchTargets.delete(sessionId);
    this.clearRemoteEvidence(sessionId);
  }

  private clearConnectionWaiting(sessionId: string): void {
    const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    for (let i = 0; i < waiting.length; i++) {
      this.clearTransientClient(waiting[i].clientId);
    }
    this.replaceConnectionWaiting(sessionId, []);
  }

  private replaceConnectionWaiting(sessionId: string, next: QueuedInputItem[]): void {
    const retry = this.topicRetries.get(sessionId);
    if (retry && !next.some((item: QueuedInputItem): boolean => item.clientId === retry.clientId)) {
      this.clearTopicRetry(sessionId);
    }
    if (next.length > 0) this.connectionWaitingBySession.set(sessionId, next);
    else {
      this.connectionWaitingBySession.delete(sessionId);
      this.connectionDispatchTargets.delete(sessionId);
    }
  }

  private clearTopicRetry(sessionId: string): void {
    const retry = this.topicRetries.get(sessionId);
    if (!retry) return;
    clearTimeout(retry.timer);
    this.topicRetries.delete(sessionId);
  }

  private scheduleTopicRetry(deviceId: string, sessionId: string, clientId: string): void {
    if (this.client?.getStatus(deviceId) !== 'online' || !this.sessionDeviceMatches(sessionId, deviceId)
      || this.connectionWaitingBySession.get(sessionId)?.[0]?.clientId !== clientId) return;
    const retry = this.topicRetries.get(sessionId) ?? new TopicRetry();
    retry.clientId = clientId;
    retry.attempts++;
    const delay = Math.min(30000, 1000 * 2 ** Math.min(retry.attempts, 5));
    clearTimeout(retry.timer);
    retry.timer = setTimeout((): void => {
      if (this.sessionDevices.get(sessionId) !== deviceId
        || !this.sessionDeviceMatches(sessionId, deviceId) || this.client?.getStatus(deviceId) !== 'online') return;
      void this.pumpConnectionWaiting(sessionId);
    }, delay);
    this.topicRetries.set(sessionId, retry);
  }

  private requeueInterruptedTopic(deviceId: string, sessionId: string, item: QueuedInputItem,
    error: Object, session?: RemoteSession): void {
    const delivery = this.localDeliveries.get(sessionId)?.get(item.clientId);
    if (!topicSendInterrupted(error) || delivery === undefined || delivery.cancelled
      || this.sessionDevices.get(sessionId) !== deviceId
      || !this.hasPersistedDocument(deviceId, sessionId, item.clientId)
      || !this.outbox(deviceId).topicBinding(deviceId, sessionId, item.clientId)) return;
    const others = (row: QueuedInputItem): boolean => row.clientId !== item.clientId;
    const projection = this.projections.get(sessionId);
    if (projection !== undefined) projection.pendingQueue = projection.pendingQueue.filter(others);
    const settling = (this.settlingBySession.get(sessionId) ?? []).filter(others);
    if (settling.length > 0) this.settlingBySession.set(sessionId, settling);
    else this.settlingBySession.delete(sessionId);
    this.clearSettlingClock(item.clientId);
    this.deferredDispatchClientIds.delete(item.clientId);
    const target = new ConnectionDispatchTarget();
    target.deviceId = deviceId;
    target.session = session;
    this.connectionDispatchTargets.set(sessionId, target);
    const waiting = [item].concat((this.connectionWaitingBySession.get(sessionId) ?? []).filter(others));
    this.connectionWaitingBySession.set(sessionId, waiting);
    this.scheduleTopicRetry(deviceId, sessionId, item.clientId);
  }

  private removeLocalProjectionItem(
    deviceId: string,
    sessionId: string,
    clientId: string,
  ): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return;
    const projection = this.projections.get(sessionId);
    if (projection !== undefined) {
      projection.pendingQueue = projection.pendingQueue.filter(
        (item: QueuedInputItem) => item.clientId !== clientId);
      this.bumpAuthorityEpoch(sessionId);
      this.projections.set(sessionId, projection);
    }
    const settling = this.settlingBySession.get(sessionId);
    if (settling !== undefined) {
      const next = settling.filter((item: QueuedInputItem) => item.clientId !== clientId);
      if (next.length > 0) this.settlingBySession.set(sessionId, next);
      else this.settlingBySession.delete(sessionId);
      this.clearSettlingClock(clientId);
    }
    this.enqueueingClientIds.delete(clientId);
    this.failedByClientId.delete(clientId);
  }

  private parkForConnection(
    deviceId: string,
    sessionId: string,
    item: QueuedInputItem,
    session?: RemoteSession,
  ): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId, true)) return;
    const target = new ConnectionDispatchTarget();
    target.deviceId = deviceId;
    target.session = session;
    this.connectionDispatchTargets.set(sessionId, target);
    const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    if (!waiting.some((queued: QueuedInputItem) => queued.clientId === item.clientId)) {
      const deliveries = this.localDeliveries.get(sessionId);
      const order = deliveries?.get(item.clientId)?.order;
      const index = order === undefined ? -1 : waiting.findIndex((row: QueuedInputItem): boolean =>
        (deliveries?.get(row.clientId)?.order ?? 0) > order);
      const next = waiting.slice();
      next.splice(index < 0 ? next.length : index, 0, item);
      this.connectionWaitingBySession.set(sessionId, next);
    }
    this.enqueueingClientIds.delete(item.clientId);
    this.failedByClientId.delete(item.clientId);
    this.notify();
  }

  /**
   * await enqueue 期间仍允许新消息追加到同一 outbox。出队必须重新读取最新队列，
   * 不能用 await 前的数组回写，否则会覆盖并丢掉刚追加的尾项。
   */
  private consumeConnectionWaitingHead(sessionId: string, clientId: string): boolean {
    const latest = this.connectionWaitingBySession.get(sessionId) ?? [];
    if (latest.length === 0 || latest[0].clientId !== clientId) return false;
    this.replaceConnectionWaiting(sessionId, latest.slice(1));
    return true;
  }

  private async pumpConnectionWaiting(sessionId: string): Promise<void> {
    if (this.connectionPumps.has(sessionId)) return;
    const target = this.connectionDispatchTargets.get(sessionId);
    if (target === undefined
      || !this.sessionDeviceMatches(sessionId, target.deviceId)) return;
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const pumpToken = ++this.nextPumpToken;
    this.connectionPumps.set(sessionId, pumpToken);
    try {
      for (;;) {
        if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
          || this.connectionPumps.get(sessionId) !== pumpToken) return;
        const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
        const currentTarget = this.connectionDispatchTargets.get(sessionId);
        if (waiting.length === 0 || currentTarget === undefined) {
          this.replaceConnectionWaiting(sessionId, []);
          return;
        }
        if (!this.sessionDeviceMatches(sessionId, currentTarget.deviceId)) return;
        const item = waiting[0];
        if (this.connectionEditLeases.has(item.clientId) || item.raw['pendingUpload'] === true) return;
        const delivery = this.localDeliveries.get(sessionId)?.get(item.clientId);
        if (delivery === undefined
          || !this.canSendInputDelivery(currentTarget.deviceId, sessionId, item.clientId)) return;
        const retry = this.topicRetries.get(sessionId);
        if (retry) clearTimeout(retry.timer);
        if (currentTarget.session) this.applySessionContextToQueuedItem(item, currentTarget.session);
        this.enqueueingClientIds.add(item.clientId);
        this.notify();
        const sendOptions: Record<string, Object> = {};
        sendOptions['sendAtMs'] = this.outbox(currentTarget.deviceId).sendTime(currentTarget.deviceId, sessionId, item.clientId);
        const remoteEvidenceAtRequestStart = this.captureRemoteEvidenceEpoch(sessionId);
        try {
          const expectedEpoch = this.captureAuthorityEpoch(sessionId);
          const result = await this.invoke(currentTarget.deviceId,
            'maker:input:enqueue', [sessionId, item.raw, sendOptions], (): void => {
              this.outbox(currentTarget.deviceId).put(currentTarget.deviceId, sessionId, item.raw, true, false, '', false,
                sendOptions['sendAtMs'] as number);
            });
          if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
            || this.connectionPumps.get(sessionId) !== pumpToken) {
            this.releaseEnqueueingForItemIfCurrent(sessionId, item);
            return;
          }
          this.applyProjectionResultIfCurrent(
            sessionId, result, expectedEpoch, item.clientId, currentTarget.deviceId);
          this.consumeConnectionWaitingHead(sessionId, item.clientId);
          this.enqueueingClientIds.delete(item.clientId);
          this.failedByClientId.delete(item.clientId);
          this.outbox(currentTarget.deviceId).remove(currentTarget.deviceId, sessionId, item.clientId);
          this.notify();
          this.emitInputAccepted(currentTarget.deviceId, sessionId, item.clientId);
        } catch (e) {
          if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
            || this.connectionPumps.get(sessionId) !== pumpToken) {
            this.recoverInterruptedEnqueue(currentTarget.deviceId, sessionId, item, delivery, e, true);
            const head = this.connectionWaitingBySession.get(sessionId)?.[0];
            if (head && topicSendInterrupted(e)) this.scheduleTopicRetry(currentTarget.deviceId, sessionId, head.clientId);
            return;
          }
          this.enqueueingClientIds.delete(item.clientId);
          if (e instanceof TopicValidationFailure && !e.retryable) {
            if (this.consumeConnectionWaitingHead(sessionId, item.clientId)) {
              this.restoreFailedQueueItem(currentTarget.deviceId, sessionId, item.clientId, e.message, item);
            }
            return;
          }
          if (isSafeUnsentDlError(e)) {
            this.parkInterruptedSend(currentTarget.deviceId, sessionId, item, delivery, currentTarget.session);
            return;
          }
          if (e instanceof TopicValidationFailure) {
            this.scheduleTopicRetry(currentTarget.deviceId, sessionId, item.clientId);
            this.notify();
            return;
          }
          const applied = await this.refresh(
            currentTarget.deviceId, sessionId, dispatchEpoch);
          if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
            || this.connectionPumps.get(sessionId) !== pumpToken) {
            this.recoverInterruptedEnqueue(currentTarget.deviceId, sessionId, item, delivery, e, true);
            return;
          }
          if ((applied && this.findItem(
            sessionId, item.clientId, currentTarget.deviceId) !== null)
            || this.hasRemoteEvidenceSince(sessionId, item.clientId, remoteEvidenceAtRequestStart)) {
            this.consumeConnectionWaitingHead(sessionId, item.clientId);
            this.notify();
            continue;
          }
          if (!this.consumeConnectionWaitingHead(sessionId, item.clientId)) return;
          const message = safeErrorMessage(e);
          this.restoreFailedQueueItem(
            currentTarget.deviceId, sessionId, item.clientId, message, item);
          this.noteUnconfirmedEnqueue(currentTarget.deviceId, sessionId, item.clientId, delivery, e);
          return;
        }
      }
    } finally {
      if (this.connectionPumps.get(sessionId) === pumpToken) {
        this.connectionPumps.delete(sessionId);
      }
    }
  }

  /** 队首失败会留在正常 pendingQueue 并阻断后续；用户重试成功后 retry() 会再次唤醒。 */
  private async pumpDeferred(sessionId: string): Promise<void> {
    if (this.deferredPumps.has(sessionId)) return;
    const target = this.deferredDispatchTargets.get(sessionId);
    if (target === undefined) return;
    this.deferredPumpRestartSessions.delete(sessionId);
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const pumpToken = ++this.nextPumpToken;
    this.deferredPumps.set(sessionId, pumpToken);
    try {
      for (;;) {
        if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
          || this.deferredPumps.get(sessionId) !== pumpToken) return;
        const currentTarget = this.deferredDispatchTargets.get(sessionId);
        const deferred = this.deferredBySession.get(sessionId) ?? [];
        if (currentTarget === undefined || deferred.length === 0) {
          if (deferred.length === 0) this.deferredDispatchTargets.delete(sessionId);
          return;
        }
        if (!this.sessionDeviceMatches(sessionId, currentTarget.deviceId)) return;
        const projectionBeforeDispatch = this.getProjection(sessionId, currentTarget.deviceId);
        let failedBarrier = false;
        this.deferredDispatchClientIds.forEach((clientId: string) => {
          if (projectionBeforeDispatch.pendingQueue.some(
            (queued: QueuedInputItem) => queued.clientId === clientId)) failedBarrier = true;
        });
        if (failedBarrier) return;
        const item = deferred[0];
        if (item.raw['pendingUpload'] === true) {
          if (this.preparingUploads.has(item.clientId) || this.failedByClientId.has(item.clientId)) return;
          const batch = this.uploads.get(item.clientId) ??
            NewSessionAttachments.fromCreationPreview(currentTarget.deviceId, item.images, item.files);
          batch.restoreTransferIds(item.raw['uploadIds']);
          this.uploads.set(item.clientId, batch);
          if (!await this.prepareUpload(currentTarget.deviceId, sessionId, item.clientId, batch)) return;
          continue;
        }
        if (!this.localDeliveries.get(sessionId)?.has(item.clientId)
          || !this.canSendInputDelivery(currentTarget.deviceId, sessionId, item.clientId)) return;
        this.applySessionContextToQueuedItem(item, currentTarget.session);
        if (deferred.length > 1) this.deferredBySession.set(sessionId, deferred.slice(1));
        else this.deferredBySession.delete(sessionId);
        const projection = this.getProjection(sessionId, currentTarget.deviceId);
        projection.sessionId = sessionId;
        projection.pendingQueue = projection.pendingQueue.concat([item]);
        this.bumpAuthorityEpoch(sessionId);
        this.projections.set(sessionId, projection);
        this.deferredDispatchClientIds.add(item.clientId);
        this.notify();
        try {
          await this.retry(currentTarget.deviceId, sessionId, item.clientId);
          if (!this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
            || this.deferredPumps.get(sessionId) !== pumpToken) return;
        } catch (e) {
          // 失败条目已由 retry 标成可见失败气泡；保留剩余 outbox，避免后发消息超车。
          return;
        }
      }
    } finally {
      if (this.deferredPumps.get(sessionId) === pumpToken) {
        this.deferredPumps.delete(sessionId);
        // 删除当前派发项会推进 dispatch 代次并终止旧 pump。只有该明确的
        // 删除重启标记才允许续发；停止、断线或全局清理不能自动绕过暂停。
        if (this.deferredPumpRestartSessions.has(sessionId)
          && this.deferredDispatchTargets.has(sessionId)
          && (this.deferredBySession.get(sessionId)?.length ?? 0) > 0) {
          this.deferredPumpRestartSessions.delete(sessionId);
          void this.pumpDeferred(sessionId);
        } else if ((this.deferredBySession.get(sessionId)?.length ?? 0) === 0) {
          this.deferredPumpRestartSessions.delete(sessionId);
        }
      }
    }
  }

  /** dialogue 的 workingDir 等字段可能到 create 后才权威，派发前统一刷新发送快照。 */
  private applySessionContextToQueuedItem(item: QueuedInputItem, session: RemoteSession): void {
    const raw = item.raw;
    raw['model'] = session.model;
    raw['effort'] = session.effort;
    raw['permissionMode'] = session.permissionMode.length > 0 ? session.permissionMode : 'ask';
    raw['workingDir'] = session.workingDir;
    const previousCreateOpts = readObj(raw, 'createOpts');
    const createOpts: Record<string, Object> = {};
    for (const key of Object.keys(previousCreateOpts)) if (key !== 'agentDeviceId') createOpts[key] = previousCreateOpts[key];
    createOpts['agentKind'] = session.agentKind === 'codex' || session.agentKind === 'pi'
      ? session.agentKind : 'claude-code';
    createOpts['workingDir'] = session.workingDir;
    createOpts['model'] = session.model;
    createOpts['effort'] = session.effort;
    createOpts['permissionMode'] = session.permissionMode.length > 0 ? session.permissionMode : 'ask';
    createOpts['fastMode'] = fastModeWireValue(session.fastMode, session.fastModeTier);
    if (session.agentDeviceId.length > 0) createOpts['agentDeviceId'] = session.agentDeviceId;
    if (session.providerId.length > 0) createOpts['providerId'] = session.providerId;
    if (session.remoteHostId.length > 0) createOpts['remoteHostId'] = session.remoteHostId;
    if (session.sdkSessionId.length > 0) createOpts['resumeSessionId'] = session.sdkSessionId;
    applyInputLanguage(raw);
    raw['createOpts'] = createOpts;
    item.raw = raw;
  }

  private clearTransientClient(clientId: string): void {
    this.connectionEditLeases.delete(clientId);
    this.enqueueingClientIds.delete(clientId);
    this.failedByClientId.delete(clientId);
    this.locallyRemovedClientIds.delete(clientId);
    this.uncertainRemovalClientIds.delete(clientId);
    this.deferredDispatchClientIds.delete(clientId);
  }

  /**
   * 旧 pump 被清理/换设备围栏拦截时，只能清理它仍然拥有的那一个对象。
   * 同名任务可能已用同一 clientId 重建，按 id 直接删除会误伤新队列的发送态。
   */
  private releaseEnqueueingForItemIfCurrent(sessionId: string, item: QueuedInputItem): void {
    let owned = false;
    const projection = this.projections.get(sessionId);
    if (projection !== undefined && projection.pendingQueue.some(
      (candidate: QueuedInputItem) => candidate === item)) owned = true;
    const waiting = this.connectionWaitingBySession.get(sessionId) ?? [];
    if (!owned && waiting.some((candidate: QueuedInputItem) => candidate === item)) owned = true;
    const deferred = this.deferredBySession.get(sessionId) ?? [];
    if (!owned && deferred.some((candidate: QueuedInputItem) => candidate === item)) owned = true;
    if (!owned) return;
    this.enqueueingClientIds.delete(item.clientId);
    this.notify();
  }

  mergeSettlingMessages(deviceId: string, sessionId: string, messages: RemoteMessage[]): RemoteMessage[] {
    const settling = this.settlingBySession.get(sessionId);
    if (!settling?.length || !this.sessionDeviceMatches(sessionId, deviceId)) return messages;
    const rows = messages.slice();
    let limit = messages.length;
    for (let i = settling.length - 1; i >= 0; i--) {
      const item = settling[i];
      if (rows.some((row: RemoteMessage): boolean => row.clientId === item.clientId)) continue;
      const message = new RemoteMessage();
      message.sessionId = sessionId;
      message.id = item.clientId;
      message.clientId = item.clientId;
      message.role = 'user';
      message.localOnly = true;
      message.createdAt = item.createdAt;
      const content: Record<string, Object> = {};
      content['text'] = queuedInputDisplayText(item);
      content['images'] = item.images;
      content['files'] = item.files;
      message.content = content;
      const anchor = this.settlingAnchors.get(item.clientId);
      let position = limit;
      if (anchor) {
        const previous = anchor.before ? messages.findIndex((row: RemoteMessage): boolean =>
          settlingIdentity(row) === anchor.before) : -1;
        if (previous >= 0) position = Math.min(previous + 1, limit);
        else {
          const next = messages.findIndex((row: RemoteMessage): boolean =>
            row.agentMeta['replyToClientId'] === item.clientId || anchor.after.has(settlingIdentity(row)));
          if (next >= 0) position = Math.min(next, limit);
        }
      }
      const current = new SettlingAnchor();
      if (position > 0) current.before = settlingIdentity(messages[position - 1]);
      for (let j = position; j < messages.length; j++) {
        const identity = settlingIdentity(messages[j]);
        if (identity) current.after.add(identity);
      }
      this.settlingAnchors.set(item.clientId, current);
      rows.splice(position, 0, message);
      limit = position;
    }
    return rows;
  }

  private noteSettlingAdded(deviceId: string, sessionId: string, clientId: string): void {
    if (!clientId || this.settlingExpiryTimers.has(clientId)) return;
    const timer = this.scheduleSettlingRead((): void => {
      this.settlingExpiryTimers.delete(clientId);
      if (this.localDeliveries.get(sessionId)?.get(clientId)?.deviceId === deviceId) {
        if (this.sessionDeviceMatches(sessionId, deviceId)) void this.refreshSettlingHistory?.(deviceId, sessionId);
      } else {
        const remaining = (this.settlingBySession.get(sessionId) ?? []).filter((item: QueuedInputItem): boolean => item.clientId !== clientId);
        if (remaining.length) this.settlingBySession.set(sessionId, remaining);
        else this.settlingBySession.delete(sessionId);
        this.clearSettlingClock(clientId);
      }
      this.notify();
    }, SETTLING_WINDOW_MS);
    this.settlingExpiryTimers.set(clientId, timer);
  }

  private clearSettlingClock(clientId: string): void {
    this.settlingAnchors.delete(clientId);
    const timer = this.settlingExpiryTimers.get(clientId);
    if (timer !== undefined) clearTimeout(timer);
    this.settlingExpiryTimers.delete(clientId);
  }

  /** settling 与 pending 必须互斥；失败时恢复唯一、可操作的 pending 气泡。 */
  private restoreFailedQueueItem(
    deviceId: string,
    sessionId: string,
    clientId: string,
    message: string,
    fallback: QueuedInputItem | null,
    allowUnavailable: boolean = false,
  ): void {
    if (!this.sessionDeviceMatches(sessionId, deviceId)
      && (!allowUnavailable || this.sessionDevices.get(sessionId) !== deviceId)) return;
    cancelSessionStart(liveActivityKey(deviceId, sessionId), clientId);
    let recovered = fallback;
    const settling = this.settlingBySession.get(sessionId);
    if (settling !== undefined) {
      const next: QueuedInputItem[] = [];
      for (let i = 0; i < settling.length; i++) {
        if (settling[i].clientId === clientId) {
          if (recovered === null) recovered = settling[i];
          this.clearSettlingClock(clientId);
        } else {
          next.push(settling[i]);
        }
      }
      if (next.length > 0) this.settlingBySession.set(sessionId, next);
      else this.settlingBySession.delete(sessionId);
    }
    const projection = this.projections.get(sessionId) ?? new InputProjectionState();
    if (recovered !== null && !projection.pendingQueue.some(
      (item: QueuedInputItem) => item.clientId === clientId)) {
      projection.sessionId = sessionId;
      projection.pendingQueue = projection.pendingQueue.concat([recovered]);
      this.bumpAuthorityEpoch(sessionId);
      this.projections.set(sessionId, projection);
    }
    this.enqueueingClientIds.delete(clientId);
    if (message.startsWith('[PRECONDITION_FAILED] MAINTENANCE_RETRY:') && recovered !== null) {
      this.outbox(deviceId).put(deviceId, sessionId, recovered.raw, false);
    }
    this.failedByClientId.set(clientId, message);
    this.notify();
  }

  private findItem(
    sessionId: string,
    clientId: string,
    deviceId: string = '',
  ): QueuedInputItem | null {
    const queue = this.getProjection(sessionId, deviceId).pendingQueue;
    for (let i = 0; i < queue.length; i++) {
      if (queue[i].clientId === clientId) return queue[i];
    }
    return null;
  }

  private nextClientId(): string {
    this.sendSequence += 1;
    return `harmony-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}-${this.sendSequence.toString(36)}`;
  }

  private buildQueuedMessage(
    session: RemoteSession,
    serialized: SerializedComposerDocument,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
    stableClientId: string = '',
    planModeOverride: boolean | null = null,
  ): QueuedInputItem {
    const trimmed = serialized.text;
    const clientId = stableClientId.length > 0 ? stableClientId : this.nextClientId();
    const createdAt = new Date().toISOString();
    const chat: Record<string, Object> = {};
    chat['clientId'] = clientId;
    chat['role'] = 'user';
    chat['content'] = trimmed;
    chat['isStreaming'] = false;
    chat['createdAt'] = createdAt;

    const createOpts: Record<string, Object> = {};
    createOpts['agentKind'] = session.agentKind === 'codex' || session.agentKind === 'pi'
      ? session.agentKind : 'claude-code';
    createOpts['workingDir'] = session.workingDir;
    createOpts['model'] = session.model;
    createOpts['effort'] = session.effort;
    createOpts['permissionMode'] = session.permissionMode.length > 0 ? session.permissionMode : 'ask';
    createOpts['planMode'] = planModeOverride === null
      ? session.planModeEnabled : planModeOverride;
    createOpts['fastMode'] = fastModeWireValue(session.fastMode, session.fastModeTier);
    createOpts['displayReasoning'] = 'summarized';
    if (session.agentDeviceId.length > 0) createOpts['agentDeviceId'] = session.agentDeviceId;
    if (session.providerId.length > 0) createOpts['providerId'] = session.providerId;
    if (session.remoteHostId.length > 0) createOpts['remoteHostId'] = session.remoteHostId;
    if (session.sdkSessionId.length > 0) createOpts['resumeSessionId'] = session.sdkSessionId;

    const raw: Record<string, Object> = {};
    raw['clientId'] = clientId;
    raw['text'] = trimmed;
    if (serialized.voiceDictation) raw['voiceDictation'] = true;
    const persisted: Record<string, Object> = {};
    persisted['text'] = trimmed;
    if (serialized.quotesEncoded) persisted['quotesEncoded'] = true;
    if (serialized.agentReferences.length > 0) persisted['agentReferences'] = serialized.agentReferences;
    if (serialized.pastedTextRanges.length > 0) persisted['pastedTextRanges'] = serialized.pastedTextRanges;
    if (serialized.slashCommandRanges.length > 0) persisted['slashCommandRanges'] = serialized.slashCommandRanges;
    this.writeQueuedAttachments(raw, chat, persisted, clientId, images, files);
    raw['persistedContent'] = JSON.stringify(persisted);
    if (serialized.agentReferences.length > 0) raw['agentReferences'] = serialized.agentReferences;
    if (trimmed.includes('://session/')) raw['sessionRefs'] = extractMobileSessionReferences(trimmed, this.referenceDevice);
    raw['model'] = session.model;
    raw['effort'] = session.effort;
    raw['permissionMode'] = session.permissionMode.length > 0 ? session.permissionMode : 'ask';
    raw['workingDir'] = session.workingDir;
    raw['chatMessage'] = chat;
    applyInputLanguage(raw);
    raw['createOpts'] = createOpts;

    const item = new QueuedInputItem();
    item.clientId = clientId;
    item.text = trimmed;
    item.persistedContent = raw['persistedContent'] as string;
    item.createdAt = createdAt;
    item.raw = raw;
    item.images = images.slice();
    item.files = files.slice();
    return item;
  }

  private writeQueuedAttachments(
    raw: Record<string, Object>,
    chat: Record<string, Object>,
    persisted: Record<string, Object>,
    clientId: string,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
  ): void {
    const imageObjects: Object[] = [];
    const fileObjects: Object[] = [];
    for (let i = 0; i < images.length; i++) {
      const image = images[i];
      const ref: Record<string, Object> = {};
      ref['url'] = image.url;
      ref['path'] = image.url;
      ref['name'] = image.originalName.length > 0 ? image.originalName : `image-${i + 1}`;
      ref['originalName'] = image.originalName;
      ref['mimeType'] = image.mimeType;
      ref['size'] = image.size;
      ref['sha256'] = image.sha256;
      if (image.base64.length > 0) ref['base64'] = image.base64;
      imageObjects.push(ref);

      const file: Record<string, Object> = {};
      file['id'] = `${clientId}-image-${i}`;
      file['name'] = ref['name'];
      file['originalName'] = ref['name'];
      file['path'] = image.url;
      file['url'] = image.url;
      file['ext'] = imageExtension(image.originalName, image.mimeType);
      file['size'] = image.size;
      file['sha256'] = image.sha256;
      file['category'] = 'image';
      file['mimeType'] = image.mimeType;
      if (image.base64.length > 0) file['base64'] = image.base64;
      fileObjects.push(file);
    }

    const persistedFiles: Object[] = [];
    const chatFiles: Object[] = [];
    for (let i = 0; i < files.length; i++) {
      const attachment = files[i];
      fileObjects.push(attachment);
      const ref: Record<string, Object> = {};
      ref['name'] = attachment.name;
      ref['path'] = attachment.path;
      if (attachment.sha256.length > 0) {
        ref['size'] = attachment.size;
        ref['sha256'] = attachment.sha256;
      }
      persistedFiles.push(ref);
      chatFiles.push(ref);
    }

    chat['images'] = imageObjects;
    chat['files'] = chatFiles;
    persisted['files'] = persistedFiles;
    const content = JSON.parse(buildPersistedUserContent('', images)) as Record<string, Object>;
    persisted['images'] = content['images'];
    // ArkTS 不支持 delete；本地解析与显示都按数组长度判断，空数组等同于无附件。
    raw['files'] = fileObjects;
  }

  private cloneItemWithText(item: QueuedInputItem, text: string): QueuedInputItem {
    const raw = JSON.parse(JSON.stringify(item.raw)) as Record<string, Object>;
    const trimmed = text.trim();
    raw['text'] = trimmed;
    let persisted: Record<string, Object> = {};
    try {
      persisted = JSON.parse(item.persistedContent) as Record<string, Object>;
    } catch (e) {
      persisted = JSON.parse(buildPersistedUserContent(trimmed, item.images)) as Record<string, Object>;
    }
    persisted['text'] = trimmed;
    // 纯文本编辑会使旧 ranges 失效，但附件与其它稳定字段必须保留。
    persisted['pastedTextRanges'] = [];
    persisted['slashCommandRanges'] = [];
    persisted['agentReferences'] = [];
    persisted['quotesEncoded'] = false;
    raw['persistedContent'] = JSON.stringify(persisted);
    raw['agentReferences'] = [];
    const chat = readObj(raw, 'chatMessage');
    chat['content'] = trimmed;
    raw['chatMessage'] = chat;
    const next = parseQueuedInputItem(raw);
    return next ?? item;
  }

  private cloneItemWithDocument(
    item: QueuedInputItem,
    serialized: SerializedComposerDocument,
    images: RemoteImageRef[],
    files: RemoteSerializedAttachment[],
  ): QueuedInputItem {
    const raw = JSON.parse(JSON.stringify(item.raw)) as Record<string, Object>;
    raw['text'] = serialized.text;
    if (serialized.voiceDictation) raw['voiceDictation'] = true;
    let persisted: Record<string, Object> = {};
    try {
      const decoded = JSON.parse(item.persistedContent) as Object;
      if (decoded !== null && typeof decoded === 'object' && !Array.isArray(decoded)) {
        persisted = decoded as Record<string, Object>;
      }
    } catch (e) {
      // Legacy rows may contain plain text rather than a JSON document.
    }
    persisted['text'] = serialized.text;
    persisted['quotesEncoded'] = serialized.quotesEncoded;
    persisted['pastedTextRanges'] = serialized.pastedTextRanges;
    persisted['slashCommandRanges'] = serialized.slashCommandRanges;
    persisted['agentReferences'] = serialized.agentReferences;
    raw['agentReferences'] = serialized.agentReferences;
    const chat = readObj(raw, 'chatMessage');
    chat['content'] = serialized.text;
    this.writeQueuedAttachments(raw, chat, persisted, item.clientId, images, files);
    raw['persistedContent'] = JSON.stringify(persisted);
    raw['chatMessage'] = chat;
    const next = parseQueuedInputItem(raw);
    if (next === null) throw new Error('Edited queued message is invalid');
    return next;
  }

  private async invoke(
    deviceId: string,
    channel: string,
    args: Object[],
    preSend: (() => void) | undefined = undefined,
  ): Promise<Object | undefined> {
    const sessionId = typeof args[0] === 'string' ? args[0] as string : '';
    const references: LocalInputDelivery[] = [];
    const deliveries = this.localDeliveries.get(sessionId);
    const ids: string[] = [];
    if (typeof args[1] === 'string') ids.push(args[1] as string);
    else if (args[1] !== undefined && args[1] !== null && typeof args[1] === 'object' && !Array.isArray(args[1])) {
      const record = args[1] as Record<string, Object>;
      const clientId = readStr(record, 'clientId');
      if (clientId.length > 0) ids.push(clientId);
      for (const clientId of readStringArray(record['deliveryClientIds'])) ids.push(clientId);
    }
    const seen = new Set<string>();
    for (const clientId of ids) {
      if (seen.has(clientId)) continue;
      seen.add(clientId);
      const delivery = deliveries?.get(clientId);
      if (delivery !== undefined && delivery.deviceId === deviceId) {
        delivery.activeReferences += 1;
        references.push(delivery);
      }
    }
    const startKey = liveActivityKey(deviceId, sessionId);
    if (channel === 'maker:input:stop') cancelSessionStart(startKey);
    if (channel === 'maker:input:remove' && typeof args[1] === 'string') cancelSessionStart(startKey, args[1] as string);
    try {
      const send = (): Promise<Object | undefined> => this.invokeOnce(deviceId, channel, args, preSend);
      const starts = channel === 'maker:input:enqueue' && !readBool(args[1] as Record<string, Object>, 'held', false);
      return await (starts ? trackSessionStart(startKey, ids[0], send, isInputHeldByHost) : send());
    } finally {
      for (const delivery of references) delivery.activeReferences -= 1;
      this.pruneConfirmedInputDeliveries(sessionId);
    }
  }

  referenceDevice: SessionDeviceLookup = () => undefined;

  async prepareReferences(device: string, raw: Record<string, Object>, steer: boolean = false): Promise<Record<string, Object>> {
    const generation = this.usageLimitScopeGeneration;
    const client = this.client;
    const current = (): void => {
      if (generation !== this.usageLimitScopeGeneration || client !== this.client) {
        throw new DlError('CANCELLED', 'Input delivery scope changed', false);
      }
    };
    const invoke = (peer: string, channel: string, args: Object[]): Promise<Object | undefined> => {
      current();
      return this.invokeOnce(peer, channel, args, current);
    };
    const prepared = steer ? await prepareMobileQueuedSessionReferencesForSteer(raw, invoke, this.referenceDevice, device)
      : await prepareMobileQueuedSessionReferences(raw, invoke, this.referenceDevice, device);
    current();
    return prepared;
  }

  private async invokeOnce(
    deviceId: string,
    channel: string,
    args: Object[],
    preSend: (() => void) | undefined = undefined,
  ): Promise<Object | undefined> {
    const client = this.client;
    if (!client) throw new Error('Device Link 未连接');
    const scopeGeneration = this.usageLimitScopeGeneration;
    const sessionId = typeof args[0] === 'string' ? args[0] as string : '';
    const dispatchEpoch = this.captureDispatchEpoch(sessionId);
    const rawInput = channel === 'maker:input:enqueue' ? args[1] : undefined;
    const clientId = rawInput !== undefined && rawInput !== null && typeof rawInput === 'object'
      && !Array.isArray(rawInput) ? readStr(rawInput as Record<string, Object>, 'clientId') : '';
    const delivery = this.localDeliveries.get(sessionId)?.get(clientId);
    if (this.linkOpener !== undefined) {
      try {
        await this.linkOpener(deviceId);
      } catch (e) {
        // link-open 自身即使 ACK 不确定，本次 maker:input 调用也还没有开始发送。
        if (e instanceof DlError) throw new DlError(e.code, e.message, false);
        const message = safeErrorMessage(e);
        throw new DlError('LINK_NOT_OPEN', message, false);
      }
    }
    if (this.verifyTopic && channel === 'maker:input:enqueue') {
      const binding = this.outbox(deviceId).topicBinding(deviceId, sessionId, clientId);
      if (binding) {
        try { await this.verifyTopic(deviceId, binding); }
        catch (error) { throw new TopicValidationFailure(error); }
        if (this.topicRetries.get(sessionId)?.clientId === clientId) this.clearTopicRetry(sessionId);
      }
    }
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    if (channel === 'maker:input:enqueue' || channel === 'maker:input:steer' || channel === 'maker:input:update-content') {
      const index = channel === 'maker:input:update-content' ? 2 : 1;
      const raw = args[index] as Record<string, Object>;
      if (channel !== 'maker:input:update-content') applyInputLanguage(raw);
      if (readStr(raw, 'text').includes('://session/') || raw['sessionRefs'] || raw['sessionRefDevices']
        || raw['trustedSessionReferenceContexts']) {
        options.args = args.slice();
        options.args[index] = await this.prepareReferences(deviceId, raw, channel === 'maker:input:steer');
      }
    }
    const durableSend = channel === 'maker:input:enqueue' && this.supportsDeliveryCheckAndRetry(deviceId, sessionId);
    if (durableSend) {
      const prepared = options.args[1] as Record<string, Object>;
      const durable: Record<string, Object> = {};
      Object.keys(prepared).forEach((key: string): void => { durable[key] = prepared[key]; });
      durable['durableDelivery'] = true;
      if (options.args === args) options.args = args.slice();
      options.args[1] = durable;
    }
    const connection = client.connectionIdentity(deviceId);
    const wasProvenUnsent = delivery?.locallyProvenUnsent ?? false;
    const wasConfirmedAbsent = delivery?.hostConfirmedAbsent ?? false;
    let attemptToken = 0;
    if (delivery !== undefined) {
      if (scopeGeneration !== this.usageLimitScopeGeneration || client !== this.client
        || this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
        || !this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)
        || !this.canSendInputDelivery(deviceId, sessionId, clientId)) {
        throw new DlError('CANCELLED', 'Input delivery scope changed', false);
      }
      attemptToken = ++delivery.attemptToken;
      delivery.durableSendAttempt = durableSend;
      delivery.locallyProvenUnsent = false;
      delivery.hostConfirmedAbsent = false;
      delivery.sendingAttempts += 1;
    }
    const guardedPreSend = (): void => {
      if (channel === 'maker:input:enqueue' && this.taskMoveBlocked(deviceId, sessionId)) {
        throw new DlError('CANCELLED', 'Input delivery scope changed', false);
      }
      if (delivery !== undefined && (scopeGeneration !== this.usageLimitScopeGeneration
        || client !== this.client || client.connectionIdentity(deviceId) !== connection
        || this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
        || delivery.attemptToken !== attemptToken || delivery.cancelled || delivery.hostObserved
        || !this.dispatchEpochIsCurrent(sessionId, dispatchEpoch))) {
        throw new DlError('CANCELLED', 'Input delivery scope changed', false);
      }
      if (preSend !== undefined) preSend();
    };
    options.preSend = guardedPreSend;
    try {
      guardedPreSend();
      const envelope = await client.invoke(deviceId, options);
      if (delivery !== undefined && (scopeGeneration !== this.usageLimitScopeGeneration
        || client !== this.client || client.connectionIdentity(deviceId) !== connection
        || this.localDeliveries.get(sessionId)?.get(clientId) !== delivery
        || !this.dispatchEpochIsCurrent(sessionId, dispatchEpoch))) {
        throw new DlError('CANCELLED', 'Input delivery response is stale', true);
      }
      if (delivery !== undefined && delivery.autoRetryUntil > 0) {
        const reply = recordOrEmpty(envelope.payload);
        if (reply['ok'] === false) {
          const rejection = readObj(reply, 'error');
          const code = readStr(rejection, 'code');
          const message = readStr(rejection, 'message');
          const refusalText = code === 'IPC_ERROR' || code === '' ? message : '[' + code + '] ' + message;
          const refused = refusalText === 'session is not active'
            || refusalText === '[PRECONDITION_FAILED] Session is not active'
            || /^\[(?:UNSUPPORTED_CAPABILITY|INVALID_PARAMS|CHANNEL_NOT_ALLOWED|REMOTE_DISABLED)\] /.test(refusalText)
            || /^\[NOT_FOUND\] Session \S+ not found$/.test(refusalText)
            || /^\[PRECONDITION_FAILED\] (?:HOST_PROFILE_IN_USE_BY_DESKTOP:|REMOTE_OPTIMISTIC_INPUT_CLEARED:|REMOTE_OPTIMISTIC_INPUT_SUPERSEDED:|Account changed before input$)/.test(refusalText);
          if (refused) {
            delivery.autoRetryUntil = 0;
          }
        }
      }
      const result = unwrapInvokeResult(envelope);
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)
        && (result as Record<string, Object>)['inputDeliveryVersion'] === 1
        && client === this.client && scopeGeneration === this.usageLimitScopeGeneration
        && client.connectionIdentity(deviceId) === connection
        && this.dispatchEpochIsCurrent(sessionId, dispatchEpoch) && this.sessionDeviceMatches(sessionId, deviceId)) {
        this.durableInputConnections.set(deviceId, connection);
      }
      return result;
    } catch (error) {
      if (delivery !== undefined && wasProvenUnsent && isSafeUnsentDlError(error)
        && scopeGeneration === this.usageLimitScopeGeneration
        && this.localDeliveries.get(sessionId)?.get(clientId) === delivery
        && delivery.attemptToken === attemptToken && !delivery.hostObserved
        && this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) {
        delivery.locallyProvenUnsent = true;
      }
      // 本轮能证明请求没发出时，电脑此前“确认未收到”的结论仍然成立。
      if (delivery !== undefined && wasConfirmedAbsent && isSafeUnsentDlError(error)
        && scopeGeneration === this.usageLimitScopeGeneration
        && this.localDeliveries.get(sessionId)?.get(clientId) === delivery
        && delivery.attemptToken === attemptToken && !delivery.hostObserved
        && this.dispatchEpochIsCurrent(sessionId, dispatchEpoch)) {
        delivery.hostConfirmedAbsent = true;
      }
      if (error instanceof DlError) throw new DlError(error.code, error.message, error.inFlight);
      throw new Error(safeErrorMessage(error));
    } finally {
      if (delivery !== undefined && attemptToken > 0) delivery.sendingAttempts -= 1;
    }
  }
}

function imageExtension(name: string, mimeType: string): string {
  const dot = name.lastIndexOf('.');
  if (dot >= 0 && dot < name.length - 1) return name.slice(dot + 1).toLowerCase();
  if (mimeType === 'image/png') return 'png';
  if (mimeType === 'image/webp') return 'webp';
  if (mimeType === 'image/gif') return 'gif';
  return 'jpg';
}

function inputQueueScopeKey(deviceId: string, sessionId: string): string {
  return deviceId + '\u0000' + sessionId;
}
