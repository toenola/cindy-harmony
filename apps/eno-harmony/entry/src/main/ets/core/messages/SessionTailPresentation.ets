import { taskErrorKey, contextOverflow, piSubscriptionCatalogMissModel } from './portable/taskPresentation';
import { providerGroupCoolingModel } from '../device-link/portable/index';
import { isProviderSafetyRefusalError } from './portable/safety';
import { invokeErrorCode } from '../device-link/InvokeError';
import { AppConfig } from '../../AppConfig';
import { readObj, readStr, RemoteMessage, RemoteSession } from '../tasks/TaskModels';

const CONTINUE_COMMON =
  ' Review the conversation above to determine how far the task progressed,' +
  ' then continue from where it left off.' +
  ' Do not repeat steps that already completed and had external effects' +
  ' (messages or comments already sent, commits already pushed, files already written).';

export const INTERRUPTED_TOOL_RESULT_GUIDANCE =
  'If the interruption left the last tool call marked as failed, interrupted, canceled, or \'rejected by user\',' +
  ' that result came from the interruption, not from the user: check what actually took effect,' +
  ' then continue without asking the user about it.';

export const CONTINUE_AFTER_APP_EXIT_PROMPT =
  `[UI_ACTION_TRIGGER] The previous turn was interrupted because the app exited mid-run.` +
  CONTINUE_COMMON;

export const CONTINUE_AFTER_ERROR_PROMPT =
  `[UI_ACTION_TRIGGER] The previous turn errored partway through.` +
  CONTINUE_COMMON;

const REMOTE_RUN_ENDED_CONTINUATION_BASE =
  `[UI_ACTION_TRIGGER] The connection to the device executing this task was interrupted and the remote run has ended. The previous turn may or may not have completed.` +
  CONTINUE_COMMON;

export const CONTINUE_AFTER_REMOTE_RUN_ENDED_PROMPT =
  `${REMOTE_RUN_ENDED_CONTINUATION_BASE} ${INTERRUPTED_TOOL_RESULT_GUIDANCE}`;

export class SessionTailPresentation {
  kind: string = '';
  clientId: string = '';
  text: string = '';
  guidance: string = '';
  providerId: string = '';
  interrupted: boolean = false;
  safetyRefusal: boolean = false;
  retryable: boolean = true;
  contextOverflow: boolean = false;
}

export function isContinuationText(text: string): boolean {
  return [CONTINUE_AFTER_APP_EXIT_PROMPT, CONTINUE_AFTER_ERROR_PROMPT,
    REMOTE_RUN_ENDED_CONTINUATION_BASE, CONTINUE_AFTER_REMOTE_RUN_ENDED_PROMPT]
    .some((prompt: string): boolean => text === prompt || text.startsWith(prompt + '\n\n[CINDY_RECOVERY_CHECKPOINT v1]'));
}

export function findErrorTailClientId(messages: RemoteMessage[]): string {
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    if (message.localOnly) continue;
    if (message.role !== 'error') return '';
    const content = errorContent(message.content);
    if (content.dismissed) return '';
    return message.clientId.length > 0 ? message.clientId : message.id;
  }
  return '';
}

export function deriveSessionTailPresentation(
  messages: RemoteMessage[],
  session: RemoteSession | undefined,
  projectionError: string,
  credentialSwitchWaiting: boolean,
  streaming: boolean,
  continuationInFlight: boolean,
  interruptAcked: boolean,
  hiddenErrorClientIds: string[],
): SessionTailPresentation | null {
  if (projectionError.length > 0 || credentialSwitchWaiting
    || streaming || continuationInFlight) return null;
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    if (message.localOnly) continue;
    if (message.role !== 'error') break;
    const content = errorContent(message.content);
    const clientId = message.clientId.length > 0 ? message.clientId : message.id;
    if (content.dismissed || hiddenErrorClientIds.includes(clientId)) return null;
    const out = new SessionTailPresentation();
    out.kind = 'error-tail';
    out.clientId = clientId;
    out.text = content.text;
    out.safetyRefusal = isProviderSafetyRefusalError(content.text, content.reason);
    out.providerId = content.providerId || readStr(message.agentMeta, 'errorProviderId').trim() || session?.providerId || '';
    out.guidance = agentErrorGuidance(content.text, content.reason, out.providerId);
    out.interrupted = content.reason === 'app-exit-interrupted';
    out.contextOverflow = isAgentContextOverflow(content.text, content.reason);
    out.retryable = content.reason !== 'acp-policy-refusal' && !out.safetyRefusal && !out.contextOverflow && !isNonRetryableError(content.text) && out.guidance !== 'v151_companion_model_required';
    if (!out.safetyRefusal && !out.retryable && !out.contextOverflow && !out.guidance) out.text = nonRetryableGuidance(content.text);
    return out;
  }
  if (interruptAcked || session === undefined || session.status !== 'active'
    || session.interruptedAwaitingAnswerAt === session.interruptedTurnStartedAt
    || session.interruptedTurnStartedAt <= 0 || session.interruptedTurnStartedAt !== session.activeTurnStartedAt) return null;
  const clearedAt = session.clearedAt.length > 0 ? Date.parse(session.clearedAt) : 0;
  if (session.activeTurnStartedAt > session.lastTurnEndedAt
    && session.activeTurnStartedAt > clearedAt) {
    const out = new SessionTailPresentation();
    out.kind = 'interrupted';
    out.interrupted = true;
    out.text = '上一次执行可能在应用退出时中断。';
    return out;
  }
  return null;
}

export class ErrorTailContent {
  rawMessage: string = '';
  text: string = '';
  reason: string = '';
  providerId: string = '';
  dismissed: boolean = false;
}

export function errorContent(value: Object | undefined): ErrorTailContent {
  const out = new ErrorTailContent();
  let record: Record<string, Object> | null = null;
  if (typeof value === 'string') {
    out.text = value;
    try {
      const parsed = JSON.parse(value) as Object;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        record = parsed as Record<string, Object>;
      }
    } catch (e) {
      return out;
    }
  } else if (value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value)) {
    record = value as Record<string, Object>;
  }
  if (record === null) return out;
  if (typeof record['message'] === 'string') out.text = record['message'] as string;
  else if (typeof record['text'] === 'string') out.text = record['text'] as string;
  if (typeof record['reason'] === 'string') out.reason = record['reason'] as string;
  out.providerId = readStr(record, 'providerId').trim();
  out.rawMessage = out.text;
  if (out.reason === 'acp-action-required') {
    const messages = readObj(readObj(record, 'actionRequired'), 'userMessages');
    const lang = AppConfig.locale;
    out.text = readStr(messages, lang) || readStr(messages, lang.split('-')[0]) || out.text;
  }
  out.dismissed = record['dismissed'] === true;
  return out;
}

/** Match the provider's context limit, not output caps, quota or a generic invalid input. */
export function isAgentContextOverflow(text: string, reason: string): boolean {
  return contextOverflow(text, reason);
}

function isNonRetryableError(text: string): boolean {
  if (text.includes('[REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED]')) return true;
  if (text.includes('[REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED]')) return true;
  return /thread not found|invalid_encrypted_content|not authenticated|unauthorized|please login/i.test(text);
}

function nonRetryableGuidance(text: string): string {
  if (/thread not found/i.test(text)) return '原有 Codex 线程已失效，请回到电脑端新建任务继续。';
  if (/invalid_encrypted_content/i.test(text)) return '当前加密内容无法由新供应商继续，请回到电脑端处理。';
  return '电脑端 Agent 尚未完成登录，请先在电脑上完成授权。';
}

export function requiresAgentErrorConfigurationChange(message: string): boolean {
  if (message.includes('[REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED]')) return true;
  if (message.includes('[REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED]')) return true;
  const prefix = /(?:^|: Error: )(?:\[IPC_ERROR\]\s*)?(?:(?:LAZY_CREATE_FAILED|REHYDRATE_FAILED):\s*)?(?=\[)/.exec(message);
  if (prefix === null) return false;
  const error = message.slice(prefix.index + prefix[0].length);
  const code = invokeErrorCode(new Error(error));
  return code === 'REMOTE_LOCAL_ATTACHMENT_UNSUPPORTED'
    || code === 'REMOTE_COMPAT_MODE_UNSUPPORTED'
    || code === 'REMOTE_LOCAL_ONLY_PROVIDER'
    || code === 'REMOTE_CODEX_SOURCE_UNSUPPORTED'
    || code === 'DEVICE_LINK_CONTROL_DISABLED'
    || code === 'REMOTE_AGENT_RESUME_UNAVAILABLE'
    || (code === 'REMOTE_AGENT_INVALID'
      && /^this conversation cannot be resumed on this computer\.?$/i.test(error.slice(error.indexOf(']') + 1).trim()));
}

const TARGET_MODEL_WINDOW_UNVERIFIED_RE =
  /^(?:\[PRECONDITION_FAILED\]\s*|PRECONDITION_FAILED:\s*)?target context window could not be verified(?: \([^()]*\))?; runtime selection was not changed(?!\w)/;
const DIAGNOSTIC_MODEL = String.raw`(?:\[redacted\]|[A-Za-z0-9][\w.-]*(?:/[A-Za-z0-9][\w.-]*(?::[A-Za-z0-9][\w.-]*)?)?)`;
const REMOTE_MODEL_WINDOW_REFUSAL_RE = new RegExp(
  String.raw`^(?:\[PRECONDITION_FAILED\]\s*|PRECONDITION_FAILED:\s*)?Cannot switch (?:from ${DIAGNOSTIC_MODEL} )?to ${DIAGNOSTIC_MODEL}\. `
    + String.raw`(?:The remote model catalog is stale\. Select the previous model or retry after the catalog refreshes\.`
    + String.raw`|(?:The target context window could not be verified in the remote catalog|The remote catalog could not be checked)\. `
    + String.raw`Select the previous model or one with a known context window\.)$`,
);

function isTargetModelWindowUnverifiedError(error: string): boolean {
  const text = error.trim();
  return TARGET_MODEL_WINDOW_UNVERIFIED_RE.test(text) || REMOTE_MODEL_WINDOW_REFUSAL_RE.test(text);
}

function isAcpModelNotOfferedStartupError(message: string): boolean {
  const detail = /^(?:LAZY_CREATE_FAILED|REHYDRATE_FAILED): (.+)$/.exec(message)?.[1];
  return detail === '[ACP_MODEL_NOT_OFFERED] The agent does not offer the selected model for this session.'
    || /^The agent does not offer model "[^"\r\n]+"$/.test(detail ?? '');
}

function isPiCatalogMissError(message: string): boolean {
  return /^LAZY_CREATE_FAILED: Model '[A-Za-z0-9][\w.-]*(?:\/[A-Za-z0-9][\w.-]*)*' is unavailable in the current Pi catalog\.(?: Choose a different model for this task\.)?(?![\s\S])/.test(message);
}

const ATTACHMENT_TRANSFER_REASON_RE = /^Attachment transfer failed \((download_timeout|download_http_403|download_http_503|integrity_mismatch|peer_denied|peer_unavailable|local_storage_failed|source_unavailable)\)$/;

export function agentErrorGuidance(message: string, reason: string, providerId: string = '', waiting: string = '',
  queuedModelUnavailable: boolean = false): string {
  if (reason === 'acp-policy-refusal') return 'v171_acpPolicyRefusal';
  const refusal = '[PRECONDITION_FAILED] 请先选择已开启的伙伴模型';
  const text = message.trim();
  if (text === refusal || text === '[IPC_ERROR] ' + refusal) return 'v151_companion_model_required';
  if (message.includes('[REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED]')) return 'v165_share_token_limit';
  if (message.includes('[REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED]')) return 'v168_owner_token_limit_paused';
  if (message.startsWith('WORKDIR_MISSING: ')) return 'v168_workdir_missing';
  if (isTargetModelWindowUnverifiedError(message)) return 'v168_target_model_window_unverified';
  if (isAcpModelNotOfferedStartupError(message)) return 'v168_acp_model_not_offered';
  if (!queuedModelUnavailable && piSubscriptionCatalogMissModel(message)) return 'v152_pool_unavailable';
  if (isPiCatalogMissError(message)) return 'v168_draft_model_unavailable';
  if (reason === 'worktree-reservation-conflict') return 'v166_worktree_reservation_conflict';
  if (reason === 'request_budget_exceeded') return 'v152_request_budget_exceeded';
  if (message.includes('[MODEL_IMAGE_INPUT_UNSUPPORTED]')) return 'v152_model_image_input_unsupported';
  const coded = /(?:^|: Error: )(?:\[IPC_ERROR\]\s*)?(?:(?:LAZY_CREATE_FAILED|REHYDRATE_FAILED):\s*)?\[([A-Z0-9_]+)\]\s*([\s\S]*)$/.exec(message);
  if (coded !== null && coded[1] === 'DEVICE_LINK_MEDIA_TRANSFER_FAILED') {
    const transferReason = ATTACHMENT_TRANSFER_REASON_RE.exec(coded[2]);
    return transferReason === null ? 'v168_attachment_transfer_failed' : 'v168_attachment_transfer_failed_' + transferReason[1];
  }
  if (coded !== null && coded[1] === 'REMOTE_AGENT_GROUP_COOLING') return 'v166_group_cooling';
  if (coded !== null && coded[1] === 'PLUGIN_ENGINE_RESUME_TIMEOUT') return 'v152_plugin_engine_resume_timeout';
  if (coded !== null && coded[1] === 'PLUGIN_ENGINE_POOL_UNAVAILABLE') {
    const rejection = coded[2].split('\n', 1)[0];
    if (rejection === 'login') return 'v152_pool_login_required';
    if (rejection === 'verification') return 'v152_pool_verification';
    if (rejection === 'quota') return 'v152_pool_model_limited';
    if (rejection === 'cooling') return 'v152_pool_cooling';
    return 'v152_pool_unavailable';
  }
  return reason === 'upstream-server-error' ? 'v151_upstream_server_error' : taskErrorKey(message, reason, providerId, waiting);
}

export function pluginPoolRetryAtMs(guidance: string, message: string, now: number): number {
  if (guidance !== 'v152_pool_model_limited' && guidance !== 'v152_pool_cooling' && guidance !== 'v166_group_cooling') return 0;
  const match = /(?:^|\n)resetAtMs=(\d{1,16})(?:\n|$)/.exec(message);
  const reset = match === null ? NaN : Number(match[1]);
  return Number.isSafeInteger(reset) && reset > now && reset <= 8.64e15 ? reset : 0;
}

export function groupCoolingGuidance(message: string, now: number, date: (ms: number) => string,
  text: (key: string, args: string[]) => string): string {
  const details = message.slice(message.indexOf('[REMOTE_AGENT_GROUP_COOLING]') + '[REMOTE_AGENT_GROUP_COOLING]'.length).trimStart();
  const model = providerGroupCoolingModel(/(?:^|\n)model=([^\r\n]{1,512})(?:\n|$)/.exec(details)?.[1]);
  const retryAt = pluginPoolRetryAtMs('v166_group_cooling', details, now);
  if (model && retryAt) return text('v166_group_model_cooling_until', [model, date(retryAt)]);
  if (model) return text('v166_group_model_cooling', [model]);
  if (retryAt) return text('v166_group_cooling_until', [date(retryAt)]);
  return text('v166_group_cooling', []);
}

export function externalErrorProviderName(providerId: string, providerName: string): string {
  if (providerId === 'xd') return '';
  if (providerId === 'openai') return 'OpenAI';
  if (providerId === 'anthropic') return 'Anthropic';
  return /^cindy(?:\s+ai)?(?:\s*·.*)?$/i.test(providerName.trim()) ? '' : providerName.trim();
}
