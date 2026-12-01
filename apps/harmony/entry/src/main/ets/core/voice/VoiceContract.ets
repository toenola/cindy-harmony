export enum VoicePhase {
  Idle = 'idle', Preparing = 'preparing', Listening = 'listening', Stopping = 'stopping',
  Transcribing = 'transcribing', Refining = 'refining', Done = 'done', Error = 'error', Cancelled = 'cancelled'
}

export enum VoiceFailure {
  Permission = 'permission', Login = 'login', Region = 'region', Capture = 'capture',
  Network = 'network', RateLimit = 'rateLimit', Empty = 'empty', Recognition = 'recognition', Refinement = 'refinement'
}

export interface VoiceSnapshot {
  runId: number
  phase: VoicePhase
  level: number
  elapsedMs: number
  partial: string
  transcript: string
  refined: string
  failure?: VoiceFailure
  errorKey?: string
  retryAfterMs?: number
}

export interface VoiceHotwordEntry { text: string; frequency: number }

export interface VoiceContext {
  asrEntries?: VoiceHotwordEntry[]
  dictionary: string[]
  history: string[]
  beforeCursor: string
  afterCursor: string
}

export interface VoiceRefineRequest {
  runId: number
  sessionId: string
  baseUrl: string
  language: string
  precedingRefinedText?: string
  transcript: string
  context: VoiceContext
  requestLimit: number
  accessToken: (refresh: boolean) => Promise<string>
  isCurrent: () => boolean
}

export interface VoiceRefiner {
  warmup(input: VoiceRefineRequest): Promise<void>
  refine(input: VoiceRefineRequest): Promise<string>
}

export interface VoicePermission {
  request(): Promise<boolean>
}

export interface VoiceStartOptions {
  language: string
  context: VoiceContext
  permission: VoicePermission
  onFrame?: (pcm: ArrayBuffer) => void
  replay?: ArrayBuffer[]
  onInsert: (runId: number, text: string) => void
}

export interface VoiceService {
  start(options: VoiceStartOptions): number
  stop(runId: number): void
  cancel(runId: number): void
  subscribe(listener: (snapshot: VoiceSnapshot) => void): () => void
}

export const VOICE_CN_URL: string = 'https://voice.cindy.com.cn'
export const VOICE_GLOBAL_URL: string = 'https://voice.cindy.app'
