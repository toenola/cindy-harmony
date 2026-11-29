import { hilog } from '@kit.PerformanceAnalysisKit';

export enum VoiceDiagnosticEvent {
  WarmupFailed = 'warmup-failed',
  RefineRejected = 'refine-rejected',
  RefineFailed = 'refine-failed',
  DictionaryLearningFailed = 'dictionary-learning-failed',
  HistoryUnavailable = 'history-unavailable'
}

/** No dynamic strings, exceptions, IDs, URLs, prompts, audio, or credentials. */
export function voiceDiagnostic(event: VoiceDiagnosticEvent, httpStatus: number = 0): void {
  hilog.debug(0, 'CindyVoice', '%{public}s status=%{public}d', event,
    Number.isInteger(httpStatus) && httpStatus >= 100 && httpStatus <= 599 ? httpStatus : 0);
}

export function voiceTicketDiagnostic(provider: string, status: number): void {
  const name = provider === 'litellm-volcengine-sauc-asr' ? 'volcengine' :
    provider === 'litellm-qwen3-asr-flash-realtime' ? 'qwen' : provider === 'litellm-gpt-realtime-whisper' ? 'whisper' : 'unknown';
  hilog.info(0, 'CindyVoice', 'ticket provider=%{public}s status=%{public}d', name, status);
}

export function voiceSocketDiagnostic(open: boolean, sent: number): void {
  hilog.info(0, 'CindyVoice', 'socket open=%{public}d sentFrames=%{public}d', open ? 1 : 0, sent);
}
