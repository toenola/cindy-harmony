import { VoiceAudioOwner } from '../voice-call/VoiceAudioOwner';
import { hilog } from '@kit.PerformanceAnalysisKit'
import { AdaptiveVoicedDetector } from './portable/AdaptiveVoicedDetector'
import { VoicePauseRefinement } from './VoicePauseRefinement'
import { voiceGzip } from './VoiceGzip'
import { util } from '@kit.ArkTS'
import { LocalSpeech, speechBudget } from './LocalSpeech'
import { VoiceCapture } from './VoiceCapture'
import { VoiceSessionClient } from './VoiceSessionClient'
import { VoiceWsClient } from './VoiceWsClient'
import { VoicePhase, VoiceFailure } from './VoiceContract'
import type { VoiceSnapshot, VoiceStartOptions, VoiceService, VoiceRefineRequest } from './VoiceContract'
import type { HostedProvider } from './portable/HostedAsrAdapters'
import { createHosted } from './portable/HostedAsrAdapters'
import { getVoiceRefiner } from './VoiceRefinement'

class RunSnapshot implements VoiceSnapshot {
  runId: number = 0
  phase: VoicePhase = VoicePhase.Idle
  level: number = 0
  elapsedMs: number = 0
  partial: string = ''
  transcript: string = ''
  refined: string = ''
  failure?: VoiceFailure
  errorKey?: string
  retryAfterMs?: number
}

class VoiceRun {
  readonly activity: AdaptiveVoicedDetector = new AdaptiveVoicedDetector()
  readonly pause: VoicePauseRefinement = new VoicePauseRefinement()
  audible: boolean = false
  raw: string = ''
  state: RunSnapshot = new RunSnapshot()
  capture: VoiceCapture = new VoiceCapture()
  session: VoiceSessionClient
  provider: HostedProvider
  valid: boolean = true
  recovering: boolean = false
  cloudRecovery?: Promise<void>
  ready?: Promise<void>
  local?: LocalSpeech
  cloudError?: Error
  connected: boolean = false
  pending: ArrayBuffer[] = []
  bytes: number = 0
  publishedAt: number = 0
  readonly options: VoiceStartOptions
  constructor(id: number, options: VoiceStartOptions) {
    this.options = options
    this.state.runId = id
    this.session = new VoiceSessionClient(options.language, () => this.valid)
    this.provider = createHosted(options.language, (name: string) => this.session.connect(name),
      (url, headers, events) => new VoiceWsClient(url, headers, events),
      (text: string) => util.TextEncoder.create('utf-8').encodeInto(text),
      (bytes: Uint8Array) => util.TextDecoder.create('utf-8').decodeToString(bytes), voiceGzip, () => this.options.context)
  }
  request(): VoiceRefineRequest {
    return { runId: this.state.runId, sessionId: this.session.sessionId, baseUrl: this.session.baseUrl,
      language: this.options.language, transcript: this.state.transcript, context: this.options.context,
      requestLimit: this.session.limit, accessToken: (refresh: boolean) => this.session.token(refresh),
      isCurrent: () => this.valid && this.session.sameAccount() }
  }
}

export class VoiceInputService implements VoiceService {
  private next: number = 0
  private run?: VoiceRun
  private last: VoiceSnapshot = new RunSnapshot()
  private waitUntil: number = 0
  private listeners: Set<(value: VoiceSnapshot) => void> = new Set()
  subscribe(listener: (value: VoiceSnapshot) => void): () => void {
    this.listeners.add(listener)
    listener(this.last)
    return () => { this.listeners.delete(listener) }
  }
  start(options: VoiceStartOptions): number {
    if (this.run || !VoiceAudioOwner.acquire(this)) return 0
    const run = new VoiceRun(++this.next, options)
    this.run = run
    this.publish(run, VoicePhase.Preparing)
    this.prepare(run).catch((error: Error) => this.fail(run, error))
    return run.state.runId
  }
  private async prepare(run: VoiceRun): Promise<void> {
    const localEnabled = /^zh(?:$|-(?:Hans|CN|SG)(?:-|$))/i.test(run.options.language) && !run.options.replay
    if (Date.now() < this.waitUntil) {
      run.session.retryAfterMs = this.waitUntil - Date.now()
      if (!localEnabled) throw new Error('rateLimit')
      run.cloudError = new Error('rateLimit')
    }
    if (!await run.options.permission.request()) throw new Error('permission')
    if (!this.current(run)) return
    if (localEnabled) {
      run.local = new LocalSpeech(run.state.runId, (text: string) => {
        if (!this.current(run) || (run.raw && !run.cloudError)) return
        run.state.partial = text
        this.publish(run, run.state.phase)
      }, () => {
        if (run.cloudError) this.useLocal(run, run.cloudError)
      })
      void run.local.start()
    }
    run.provider.onEvent((event) => {
      if (!this.current(run)) return
      if (run.cloudError) return
      if (run.local?.ready && (event.type === 'disconnected' || event.type === 'error')) {
        if (run.recovering) return
        const issue = new Error(event.type === 'disconnected' ? 'network' : 'recognition')
        if (run.cloudRecovery || !run.provider.recover) {
          this.useLocal(run, issue)
          return
        }
        run.recovering = true
        run.cloudRecovery = speechBudget(run.provider.recover(), 3000).then((recovered: boolean) => {
          if (!recovered) this.useLocal(run, issue)
        }, () => this.useLocal(run, issue)).finally(() => { run.recovering = false })
      } else if (event.type === 'stable' || event.type === 'partial') {
        run.raw = event.text ?? ''
        run.pause.noteTranscript(run.raw, Date.now())
        run.state.partial = run.pause.composePreview(run.raw, run.session.sessionId)
        if (event.type === 'stable') run.state.transcript = run.raw
        this.publish(run, run.state.phase)
      } else if (run.options.replay && run.state.phase === VoicePhase.Transcribing &&
        (event.type === 'disconnected' || event.type === 'error')) {
        this.fail(run, new Error(event.type === 'disconnected' ? 'network' : 'recognition'))
      } else if ((event.type === 'disconnected' || event.type === 'error') && run.state.phase === VoicePhase.Listening &&
        !run.recovering) {
        run.recovering = true
        if (run.provider.recover) {
          const recovery = run.provider.recover().then(() => {
            run.recovering = false
            run.cloudRecovery = undefined
          }).catch((error: Error) => this.fail(run, error))
          if (run.local) run.cloudRecovery = recovery
        } else this.fail(run, new Error('network'))
      }
    })
    run.ready = run.cloudError ? Promise.resolve() : run.provider.start().then(() => {
      if (!this.current(run)) return
      if (run.cloudError) return
      run.connected = true
      for (const frame of run.pending) run.provider.appendAudio(frame)
      run.pending = []
      if (run.session.limit > 0) getVoiceRefiner().warmup(run.request()).catch(() => {})
    })
    if (run.local) run.ready = run.ready.catch((error: Error) => this.useLocal(run, error))
    else run.ready.catch((error: Error) => this.fail(run, error))
    if (run.options.replay) {
      this.publish(run, VoicePhase.Transcribing)
      await run.ready
      if (!this.current(run)) return
      // The Mobile replay path emits 200 ms PCM packets, including one final partial packet.
      let packet = new Uint8Array(6400)
      let used = 0
      for (const frame of run.options.replay) {
        const bytes = new Uint8Array(frame)
        let offset = 0
        while (offset < bytes.length) {
          if (!this.current(run)) return
          const count = Math.min(packet.length - used, bytes.length - offset)
          packet.set(bytes.subarray(offset, offset + count), used)
          used += count
          offset += count
          if (used === packet.length) {
            run.provider.appendAudio(packet.buffer)
            packet = new Uint8Array(6400)
            used = 0
          }
        }
      }
      if (!this.current(run)) return
      if (used > 0) run.provider.appendAudio(packet.buffer.slice(0, used))
      await this.finish(run)
      return
    }
    await run.capture.start((pcm: ArrayBuffer) => {
      if (!this.current(run) || run.state.phase !== VoicePhase.Listening) return
      run.options.onFrame?.(pcm)
      run.bytes += pcm.byteLength
      if (run.bytes > 64 * 1024 * 1024) { this.stop(run.state.runId); return }
      run.local?.append(pcm)
      if (!run.cloudError) {
        if (run.connected) run.provider.appendAudio(pcm)
        else run.pending.push(pcm)
      }
      run.state.elapsedMs = Math.floor(run.bytes / 32)
      const now = Date.now()
      const samples = new Int16Array(pcm, 0, Math.floor(pcm.byteLength / 2))
      let power = 0
      let peak = 0
      for (let i = 0; i < samples.length; i++) {
        power += samples[i] * samples[i]
        peak = Math.max(peak, Math.abs(samples[i]))
      }
      if (peak >= 128 || (samples.length > 0 && power >= samples.length * 32 * 32)) run.audible = true
      if (run.activity.observe(pcm).voiced) run.pause.noteSound(now)
      const input = run.request()
      if (!run.cloudError) run.pause.tick(now, input, (preview: string) => {
        if (this.run !== run || !this.current(run) || run.session.sessionId !== input.sessionId ||
          run.state.phase !== VoicePhase.Listening) return
        run.state.partial = preview
        this.publish(run, VoicePhase.Listening)
      })
      if (now - run.publishedAt < 80) return
      run.publishedAt = now
      run.state.level = Math.min(1, Math.sqrt(power / Math.max(1, samples.length)) / 8192)
      this.publish(run, VoicePhase.Listening)
    })
    if (!this.current(run)) return
    run.pause.noteSound(Date.now())
    this.publish(run, VoicePhase.Listening)
  }
  stop(id: number): void {
    const run = this.run
    if (!run || run.state.runId !== id) return
    if (run.state.phase === VoicePhase.Preparing) { this.cancel(id); return }
    if (run.state.phase !== VoicePhase.Listening) return
    this.publish(run, VoicePhase.Stopping)
    this.finish(run).catch((error: Error) => this.fail(run, error))
  }
  private useLocal(run: VoiceRun, error: Error): void {
    if (!this.current(run)) return
    if (run.local?.failed && !(run.state.phase === VoicePhase.Transcribing && run.raw.trim())) {
      this.fail(run, error)
      return
    }
    run.cloudError = error
    run.pending = []
    run.state.partial = run.local?.text ?? ''
    this.publish(run, run.state.phase)
  }
  private async flushCloud(run: VoiceRun): Promise<void> {
    await run.ready
    if (run.cloudRecovery) await run.cloudRecovery
    if (this.current(run) && !run.cloudError) await run.provider.flushAudio()
  }
  private async finish(run: VoiceRun): Promise<void> {
    await run.capture.close()
    if (!this.current(run)) return
    this.publish(run, VoicePhase.Transcribing)
    if (run.local && !run.local.failed) {
      const local = speechBudget(run.local.finish(), 1200)
      try {
        if (!run.cloudError && !await speechBudget(this.flushCloud(run), 4000)) this.useLocal(run, new Error('network'))
      } catch (error) {
        this.useLocal(run, error as Error)
      }
      if (!this.current(run)) return
      if (run.cloudError || !run.raw.trim()) {
        await local
        if (!this.current(run)) return
        if (!run.local.failed && run.local.text.trim()) run.raw = run.local.text
        else if (!run.raw.trim()) throw run.cloudError ?? new Error('empty')
        run.state.partial = run.raw
      }
      run.local.close()
    } else await this.flushCloud(run)
    if (!this.current(run)) return
    const original = run.raw.trim() || run.state.transcript.trim()
    if (!original) throw new Error('empty')
    run.state.transcript = original
    if (!run.cloudError && run.session.limit > 0) {
      this.publish(run, VoicePhase.Refining)
      try {
        const result = await run.pause.finalize(run.request())
        if (!this.current(run)) return
        if (result.refined) run.state.refined = result.text.trim()
      }
      catch (_) { run.state.failure = VoiceFailure.Refinement; run.state.errorKey = 'composer.voice.refinement' }
    }
    if (!this.current(run)) return
    run.options.onInsert(run.state.runId, run.state.refined || original)
    if (run.valid) this.end(run, VoicePhase.Done)
  }
  cancel(id: number): void {
    const run = this.run
    if (run && run.state.runId === id) this.end(run, VoicePhase.Cancelled)
  }
  private current(run: VoiceRun): boolean {
    if (!run.valid) return false
    if (!run.session.sameAccount()) { this.cancel(run.state.runId); return false }
    return true
  }
  private fail(run: VoiceRun, error: Error): void {
    if (!this.current(run)) return
    let failure = VoiceFailure.Recognition
    switch (error.message) {
      case 'rateLimit': failure = VoiceFailure.RateLimit; break
      case 'permission': failure = VoiceFailure.Permission; break
      case 'login': failure = VoiceFailure.Login; break
      case 'region': failure = VoiceFailure.Region; break
      case 'empty': failure = VoiceFailure.Empty; break
      case 'capture': failure = VoiceFailure.Capture; break
      case 'network': failure = VoiceFailure.Network; break
    }
    run.state.failure = failure
    run.state.errorKey = 'composer.voice.' + failure
    if (failure === VoiceFailure.RateLimit) {
      run.state.retryAfterMs = run.session.retryAfterMs
      if (this.waitUntil <= Date.now()) this.waitUntil = Date.now() + run.session.retryAfterMs
    }
    this.end(run, VoicePhase.Error)
  }
  private end(run: VoiceRun, phase: VoicePhase): void {
    hilog.info(0, 'CindyVoice', 'end=%{public}s failure=%{public}s audible=%{public}d audioBytes=%{public}d textLength=%{public}d',
      phase, run.state.failure ?? 'none', run.audible ? 1 : 0, run.bytes, run.raw.length)
    run.valid = false
    run.local?.close()
    run.pause.dispose()
    run.pending = []
    run.session.close()
    run.capture.close().catch(() => {})
    run.provider.stop().catch(() => {})
    this.run = undefined
    VoiceAudioOwner.release(this)
    this.publish(run, phase)
  }
  private publish(run: VoiceRun, phase: VoicePhase): void {
    const state = run.state
    state.phase = phase
    const value: VoiceSnapshot = { runId: state.runId, phase: phase, level: state.level, elapsedMs: state.elapsedMs,
      partial: state.partial, transcript: state.transcript, refined: state.refined, failure: state.failure,
      errorKey: state.errorKey, retryAfterMs: state.retryAfterMs }
    this.last = value
    this.listeners.forEach((listener) => listener(value))
  }
}
const service: VoiceService = new VoiceInputService()
export function getVoiceInputService(): VoiceService { return service }
