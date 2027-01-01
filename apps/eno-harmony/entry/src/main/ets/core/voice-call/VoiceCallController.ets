import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { readNum, readObj, readStr } from '../tasks/TaskModels';
import { VoiceMicrophonePermission } from '../voice/VoiceCapture';
import { VoiceAudioOwner } from './VoiceAudioOwner';
import { DuplexAudio, VoiceCallAudio } from './DuplexAudio';
import { ReplySegment } from './ReplyReadAloud';
import { remoteVoiceExitIntent } from './VoiceExitIntent';

export class VoiceTarget {
  deviceId: string = '';
  sessionId: string = '';
  botId: string = '';
  title: string = '';
}

export class VoiceTurn {
  id: string = '';
  role: string = '';
  text: string = '';
  failed: boolean = false;
}

export class VoiceHandoff {
  id: string = '';
  text: string = '';
  state: string = '';
}

export class VoiceRecord {
  callId: string = '';
  startedAt: number = 0;
  endedAt?: number;
  turns: VoiceTurn[] = [];
  handoffs: VoiceHandoff[] = [];
}

export class VoiceState {
  target: VoiceTarget = new VoiceTarget();
  phase: string = 'idle';
  messageId: string = '';
  draft: string = '';
  muted: boolean = false;
  changing: boolean = false;
  record: VoiceRecord = new VoiceRecord();
  remaining: number = 0;
  error: ResourceStr = '';
  model: string = '';
  started: number = 0;
}

export type VoiceRpc = (device: string, request: Record<string, Object>, timeout: number) => Promise<Record<string, Object>>;

const AUDIO_STARTUP_TIMEOUT_MS = 60000;

export class VoiceCallDevices {
  audio(call: boolean, onInterrupt: () => void): VoiceCallAudio {
    return new DuplexAudio(call, onInterrupt);
  }

  requestPermission(context: common.UIAbilityContext | null): Promise<boolean> {
    return context ? new VoiceMicrophonePermission(context).request() : Promise.resolve(false);
  }

  schedule(handler: () => void, delay: number): number { return setTimeout(handler, delay); }

  cancel(timer: number): void { clearTimeout(timer); }
}

class Run {
  id: string = util.generateRandomUUID();
  state: VoiceState = new VoiceState();
  audio: VoiceCallAudio;
  audioStartupTimer: number = -1;
  finishAudioStartup?: () => void;
  opened: boolean = false;
  modelName: string = '';
  preview: boolean = false;

  updateModel(value: string): void {
    const model = value.trim();
    this.state.model = model && model.length <= 128 ? model : this.modelName;
  }
  generation: number = 0;
  ping: number = -1;
  deadline: number = -1;
  farewell: number = -1;
  segment: ReplySegment = new ReplySegment();
  count: number = 0;
  index: number = 0;
  sequence: Map<string, number> = new Map();
  sending: boolean = false;
  pending: Uint8Array = new Uint8Array(0);
  constructor(target: VoiceTarget, message: string, devices: VoiceCallDevices, interrupt: () => void) {
    this.state.target = target;
    this.state.messageId = message;
    this.state.phase = message ? 'reading' : 'starting';
    this.audio = devices.audio(!message, interrupt);
  }
}

export class VoiceCallController {
  private rpc: VoiceRpc;
  private devices: VoiceCallDevices;
  private active?: Run;
  private listeners: Set<(state: VoiceState) => void> = new Set();
  private codec = new util.Base64Helper();
  private question?: (text: string) => void;
  state = new VoiceState();

  constructor(rpc: VoiceRpc, devices: VoiceCallDevices = new VoiceCallDevices()) {
    this.rpc = rpc;
    this.devices = devices;
  }

  subscribe(listener: (state: VoiceState) => void): () => void {
    this.listeners.add(listener);
    listener(this.state);
    return (): void => { this.listeners.delete(listener); };
  }

  private emit(): void { this.listeners.forEach((fn) => fn(this.state)); }

  private scope(target: VoiceTarget, op: string): Record<string, Object> {
    const request: Record<string, Object> = { 'op': op, 'sessionId': target.sessionId };
    if (target.botId) request['botId'] = target.botId;
    return request;
  }

  probe(target: VoiceTarget): Promise<Record<string, Object>> {
    return this.rpc(target.deviceId, this.scope(target, 'probe'), 30000);
  }

  private send(run: Run, op: string, fields: Record<string, Object> = {}): Promise<Record<string, Object>> {
    fields['op'] = op;
    fields['callId'] = run.id;
    return this.rpc(run.state.target.deviceId, fields, op === 'audio' ? 8000 : 30000);
  }

  private async begin(target: VoiceTarget, message: string): Promise<Run | undefined> {
    if (this.active && !this.active.state.messageId) return undefined;
    const previous = this.end();
    const run = new Run(target, message, this.devices, (): void => {
      if (run === this.active) this.background();
    });
    if (!VoiceAudioOwner.acquire(run)) {
      this.state.error = $r('app.string.sys_recording');
      this.state.phase = 'error'; this.emit(); return undefined;
    }
    this.active = run;
    this.state = run.state;
    this.emit();
    await previous;
    return run === this.active ? run : undefined;
  }

  async start(target: VoiceTarget, context: common.UIAbilityContext | null): Promise<void> {
    const run = await this.begin(target, '');
    if (!run) return;
    try {
      const allowed = await this.devices.requestPermission(context);
      if (run !== this.active) return;
      if (!allowed) { this.fail(run, $r('app.string.sys_mic')); return; }
      const result = await this.send(run, 'start', this.scope(target, 'start'));
      if (run !== this.active) { await this.send(run, 'end'); return; }
      run.opened = true;
      run.generation = readNum(result, 'inputGeneration', 0);
      run.modelName = readStr(result, 'modelName');
      run.updateModel(readStr(result, 'serverModel'));
      this.heartbeat(run);
      const cancelled = new Promise<void>((resolve) => { run.finishAudioStartup = (): void => resolve(); });
      run.audioStartupTimer = this.devices.schedule((): void => {
        this.fail(run, $r('app.string.sys_mic_failed'));
      }, AUDIO_STARTUP_TIMEOUT_MS);
      await Promise.race([this.startAudio(run, result), cancelled]);
    } catch (_) { this.fail(run, run.opened ? $r('app.string.sys_mic_failed') : $r('app.string.sys_call_failed')); }
    finally {
      this.devices.cancel(run.audioStartupTimer);
      run.finishAudioStartup = undefined;
    }
  }

  private async startAudio(run: Run, result: Record<string, Object>): Promise<void> {
    await run.audio.start((data: ArrayBuffer): void => this.capture(run, data));
    if (run !== this.active) return;
    run.state.phase = 'listening';
    run.state.started = Date.now();
    this.emit();
    if (run !== this.active) return;
    if (this.question) this.control(run, 'set-question', { 'pending': true });
    else if (result['openingGreeting'] === true) this.control(run, 'play-opening-greeting');
  }

  private capture(run: Run, data: ArrayBuffer): void {
    if (run !== this.active || run.state.muted || run.state.changing || run.state.phase === 'reconnecting') return;
    if (run.pending.length + data.byteLength > 32000) { this.fail(run, $r('app.string.sys_upload')); return; }
    const bytes = new Uint8Array(run.pending.length + data.byteLength);
    bytes.set(run.pending);
    bytes.set(new Uint8Array(data), run.pending.length);
    run.pending = bytes;
    if (!run.sending) void this.flush(run);
  }

  private async flush(run: Run): Promise<void> {
    run.sending = true;
    try {
      while (this.active === run && run.pending.length) {
        const data = run.pending;
        run.pending = new Uint8Array(0);
        await this.send(run, 'audio', { 'pcmBase64': this.codec.encodeToStringSync(data), 'inputGeneration': run.generation });
      }
    } catch (_) { this.fail(run, $r('app.string.sys_upload')); }
    finally { run.sending = false; }
  }

  private heartbeat(run: Run): void {
    run.ping = this.devices.schedule(async (): Promise<void> => {
      if (run !== this.active) return;
      try {
        await this.send(run, 'ping');
        if (run === this.active) this.heartbeat(run);
      } catch (_) { this.fail(run, $r('app.string.sys_offline')); }
    }, 15000);
  }

  async readReply(target: VoiceTarget, messageId: string): Promise<void> {
    if (!messageId || this.active?.state.messageId === messageId) return;
    const run = await this.begin(target, messageId);
    if (!run) return;
    try {
      const fields = this.scope(target, 'open-reply');
      fields['messageId'] = messageId;
      run.opened = true;
      const result = await this.send(run, 'open-reply', fields);
      if (run !== this.active) { await this.send(run, 'end'); return; }
      run.count = readNum(result, 'count', 0);
      if (!Number.isSafeInteger(run.count) || run.count < 1) throw new Error('INVALID_AUDIO');
      this.heartbeat(run);
      this.nextSegment(run);
    } catch (_) { this.fail(run, $r('app.string.sys_read_failed')); }
  }

  private nextSegment(run: Run): void {
    if (run.index === run.count) { void this.end(); return; }
    run.segment = new ReplySegment();
    run.deadline = setTimeout(() => this.fail(run, $r('app.string.sys_receive_timeout')), 45000);
    this.control(run, 'read-segment', { 'index': run.index });
  }

  ownsPreview(id: string): boolean {
    return this.active?.id === id && this.active.preview;
  }

  async preview(device: string, selection: Record<string, Object>, text: string): Promise<void> {
    const target = new VoiceTarget();
    target.deviceId = device;
    const run = await this.begin(target, readStr(selection, 'voice'));
    if (!run) return;
    run.preview = true;
    run.opened = true;
    run.deadline = setTimeout((): void => this.fail(run, $r('app.string.v171_voice_previewFailed')), 45000);
    try {
      await this.send(run, 'preview-voice', { 'selection': selection, 'text': text });
    } catch (error) {
      const message = (error as Error).message;
      this.fail(run, /VOICE_CONVERSATION_BUSY/.test(message) ? $r('app.string.v171_voice_previewBusy') :
        /quota/i.test(message) ? $r('app.string.v171_voice_previewQuota') : $r('app.string.v171_voice_previewFailed'));
    }
  }

  private async play(run: Run, frame: Record<string, Object>): Promise<void> {
    const id = readStr(frame, 'itemId');
    const done = frame['done'] === true;
    const rate = readNum(frame, 'sampleRate', 0);
    if (!Number.isFinite(rate) || rate <= 0) return;
    const seq = readNum(frame, 'seq', -1);
    const encoded = readStr(frame, 'pcmBase64');
    const bytes = encoded ? this.codec.decodeSync(encoded) : new Uint8Array(0);
    if (run.state.messageId) {
      if (id !== (run.preview ? run.id : String(run.index))) return;
      const pcm = run.segment.append(seq, bytes, done);
      if (!pcm) return;
      if (run.preview) run.opened = false;
      clearTimeout(run.deadline);
      run.deadline = setTimeout(() => this.fail(run, $r('app.string.sys_play_timeout')), 15000 + pcm.length * 500 / rate);
      await run.audio.play(id, pcm, rate, true);
      if (run !== this.active) return;
      clearTimeout(run.deadline);
      if (run.preview) { void this.end(); return; }
      run.index++;
      this.nextSegment(run);
      return;
    }
    if (this.question) { this.interrupt(); return; }
    if (seq !== (run.sequence.get(id) ?? 0)) throw new Error('AUDIO_INTERRUPTED');
    run.sequence.set(id, seq + 1);
    if (run.state.phase !== 'speaking') { run.state.phase = 'speaking'; this.emit(); }
    await run.audio.play(id, bytes, rate, done);
    if (run === this.active && done && run.state.phase === 'speaking') {
      run.state.phase = 'listening';
      this.emit();
    }
  }

  receive(device: string, payload: Record<string, Object>): void {
    const run = this.active;
    if (!run || run.state.target.deviceId !== device || payload['callId'] !== run.id) return;
    const frame = readObj(payload, 'event');
    const type = readStr(frame, 'type');
    if (run.preview && !run.opened) return;
    if (type === 'ended') { void this.end(); return; }
    if (type === 'error') { this.fail(run, readStr(frame, 'text') || $r('app.string.sys_voice_failed')); return; }
    if (type === 'realtime-audio-chunk') {
      void this.play(run, frame).catch(() => this.fail(run, $r('app.string.sys_interrupted')));
      return;
    }
    if (run.state.messageId) return;
    const text = readStr(frame, 'text').trim();
    if (type === 'call-record') run.state.record = frame['record'] as VoiceRecord;
    if (type === 'draft' || type === 'realtime-input-start' || type === 'utterance' || type === 'realtime-utterance') {
      this.cancelExit();
      run.state.draft = type === 'draft' ? text : '';
      if (type === 'realtime-input-start') run.state.phase = 'listening';
      if (type === 'utterance' || type === 'realtime-utterance') {
        const intent = remoteVoiceExitIntent(text);
        if (intent === 'command') { void this.end(); return; }
        if (intent === 'farewell') {
          run.state.remaining = 5;
          run.farewell = setInterval(() => {
            if (--run.state.remaining === 0) void this.end();
            else this.emit();
          }, 1000);
        } else if (text && (type === 'utterance' || frame['question'] === true)) this.question?.(text);
      }
    }
    if (type === 'realtime-model') run.updateModel(readStr(frame, 'serverModel'));
    if (type === 'realtime-thinking') run.state.phase = 'thinking';
    if (type === 'realtime-reconnecting') {
      run.updateModel('');
      run.audio.interrupt();
      run.pending = new Uint8Array(0);
      run.state.phase = 'reconnecting';
    }
    if (type === 'realtime-reconnected') run.state.phase = 'listening';
    if (type === 'realtime-interrupt') this.interrupt(readNum(frame, 'throughResponse', 0));
    this.emit();
  }

  private control(run: Run, op: string, fields: Record<string, Object> = {}): void {
    void this.send(run, op, fields).catch(() => this.fail(run, $r('app.string.sys_request_failed')));
  }

  setQuestion(receive?: (text: string) => void): void {
    this.question = receive;
    if (this.active && !this.active.state.messageId && this.active.opened) {
      this.control(this.active, 'set-question', { 'pending': !!receive });
    }
  }

  cancelExit(): void {
    if (!this.active) return;
    clearInterval(this.active.farewell);
    this.state.remaining = 0;
    this.emit();
  }

  async toggleMute(): Promise<void> {
    const run = this.active;
    if (!run || !run.opened || run.state.changing || run.state.messageId) return;
    run.state.changing = true;
    run.pending = new Uint8Array(0);
    this.emit();
    try {
      const result = await this.send(run, 'set-muted', { 'muted': !run.state.muted });
      if (run !== this.active) return;
      run.generation = readNum(result, 'inputGeneration', run.generation);
      run.state.muted = !run.state.muted;
      run.state.changing = false;
      this.emit();
    } catch (_) { this.fail(run, $r('app.string.sys_mute_failed')); }
  }

  interrupt(through?: number): void {
    const run = this.active;
    if (!run || run.state.messageId) return;
    const fields: Record<string, Object> = {};
    const position = run.audio.interrupt();
    if (position) fields['position'] = position;
    if (through !== undefined) fields['throughResponse'] = through;
    run.state.phase = 'listening';
    this.emit();
    this.control(run, 'interrupt', fields);
  }

  finishUtterance(): void {
    if (this.active && !this.state.messageId) this.control(this.active, 'finish-utterance');
  }

  disconnected(device: string = ''): void {
    if (this.active && (!device || device === this.state.target.deviceId)) this.fail(this.active, $r('app.string.sys_offline'));
  }

  reset(): void {
    if (this.active) this.active.opened = false;
    void this.end();
  }

  background(): void {
    if (!this.active) return;
    void this.end(this.state.messageId ? 'idle' : 'paused');
  }

  private fail(run: Run, message: ResourceStr): void {
    if (this.active === run) void this.end('error', message);
  }

  async end(phase: string = 'idle', error: ResourceStr = ''): Promise<void> {
    const run = this.active;
    this.active = undefined;
    if (run) {
      this.devices.cancel(run.ping);
      this.devices.cancel(run.audioStartupTimer);
      run.finishAudioStartup?.();
      clearTimeout(run.deadline);
      clearInterval(run.farewell);
      run.audio.close();
      VoiceAudioOwner.release(run);
    }
    if (phase === 'idle') { this.state = new VoiceState(); this.question = undefined; }
    this.state.model = '';
    this.state.phase = phase;
    this.state.error = error;
    this.emit();
    if (run?.opened) await this.send(run, 'end').catch((): void => {});
  }
}
