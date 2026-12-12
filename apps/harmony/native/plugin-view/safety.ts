import { isProviderSafetyRefusalError } from '../../../../packages/maker-shared/src/errorRedaction';
import { stripCodexGatewayWirePrefix } from '../../../../packages/model-providers/src/classification';
import { syncSafetyRefusalEpisode, armSafetyRefusalAutoRetry, disarmSafetyRefusalAutoRetry,
  noteSafetyRefusalModelSwitchedInEpisode, hasSwitchedSafetyRefusalModel, effectiveSafetyRefusalModelId,
  type SafetyRefusalEpisodeState, type SafetyRefusalActiveIdentity } from '../../../../packages/maker-shared/src/safetyRefusalUiState';

export { isProviderSafetyRefusalError };
const SAFETY_VENDOR_ID_PREFIX =
  /^(?:chatgpt|codex|openai-codex|x-ai|x-ai-grok|xai|anthropic-claude|anthropic|openai|google|deepseek-ai|deepseek|z-ai|zhipu|zai-org|moonshotai|moonshot|minimax|qwen|alibaba|bytedance-seed|bytedance|tencent|xiaomimimo|xiaomi|meta-llama|meta|nvidia|mistralai|mistral|cohere|amazon|stepfun|baichuan|01-ai|perplexity|microsoft|ibm|poolside|iflytek)\//i;

export function canonicalSafetyModelId(raw: string | null | undefined): string | null {
  const cleaned = (raw ?? '')
    .trim()
    .replace(/#billing=(?:api|subscription)$/i, '')
    .replace(/^byok-[^/]+\//i, '')
    .toLowerCase();
  if (!cleaned) return null;
  let id = stripCodexGatewayWirePrefix(cleaned).replace(/\[\d+[km]\]$/i, '');
  id = id
    .replace(/^x-ai\//i, 'xai/')
    .replace(/^(?:global|us|eu|jp|au|ap)\./i, '')
    .replace(/^(?:anthropic|meta|amazon|cohere|mistral|deepseek|ai21|twelvelabs|writer)\./i, '')
    .replace(/^(?:@cf\/|workers-ai\/(?:@cf\/)?|accounts\/fireworks\/(?:models|routers)\/)/i, '')
    .replace(SAFETY_VENDOR_ID_PREFIX, '')
    .replace(/(claude-(?:opus|sonnet|haiku|fable|mythos)-\d+)\.(\d+)/i, '$1-$2')
    .replace(/v(\d+)p(\d+)/i, 'v$1.$2');
  return id || cleaned;
}

export class SafetyRetry {
  private episode: SafetyRefusalEpisodeState | null = null;
  private active: SafetyRefusalActiveIdentity | null = null;
  private sessionId = '';
  private model = '';
  private client = '';
  private recovery = '';
  private get context() {
    return { sessionId: this.sessionId, active: this.active, fallbackRefusedCanonicalModel: canonicalSafetyModelId(this.model) };
  }
  sync(session: string, model: string, surface: string, live: string, persisted: string, client: string,
    recovery: string, staged: string, busy: boolean) {
    this.active = surface ? { surface: surface === 'live' ? 'live' : 'tail',
      liveInstanceId: live || null, persistedMessageId: persisted || null } : null;
    this.sessionId = session;
    this.model = model;
    this.client = client;
    this.recovery = recovery;
    this.episode = syncSafetyRefusalEpisode(this.episode, { ...this.context,
      persistedCanonicalModel: canonicalSafetyModelId(model), stagedSelectionKey: staged || null, isBusyOrRunning: busy });
    return this.status();
  }
  private status() {
    if (!this.episode) return '';
    const effective = effectiveSafetyRefusalModelId(this.episode, this.sessionId, this.active, this.model);
    return hasSwitchedSafetyRefusalModel(this.episode, this.sessionId, this.active,
      canonicalSafetyModelId(effective)) ? 'switched' : 'refused';
  }
  arm() {
    this.episode = armSafetyRefusalAutoRetry(this.episode, { ...this.context,
      capturedRecoveryClientId: this.client || null, capturedTailRecoveryId: this.recovery });
  }
  cancel() { this.episode = disarmSafetyRefusalAutoRetry(this.episode); }
  capture() { return this.episode?.pendingAutoRetry ?? this.episode; }
  accept(captured: unknown, modelId: string, selectionKey: string) {
    if (!captured || captured !== this.capture() || !this.active) return '';
    const pending = this.episode?.pendingAutoRetry;
    this.episode = noteSafetyRefusalModelSwitchedInEpisode(this.episode, { ...this.context, modelId,
      ...(selectionKey ? { source: 'staged-model-group' as const, selectionKey } : {}) });
    this.cancel();
    if (!pending || this.status() !== 'switched') return '';
    if (this.active.surface === 'live' && ((pending.capturedRecoveryClientId ?? '') !== this.client
      || pending.capturedTailRecoveryId !== this.recovery)) return '';
    return this.active.surface;
  }
}
