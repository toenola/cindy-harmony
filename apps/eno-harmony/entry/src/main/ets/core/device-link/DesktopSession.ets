import { readStr, recordOrEmpty } from '../tasks/TaskModels';

export class DesktopDisplay {
  id: string = '';
  name: string = '';
  width: number = 0;
  height: number = 0;
}

export class DesktopState {
  displays: DesktopDisplay[] = [];
  display: DesktopDisplay = new DesktopDisplay();
  windows: boolean = false;
  privacySupported: boolean = false;
  privacy: boolean = false;
  controlling: boolean = false;
  canControl: boolean = false;
  clipboard: boolean = false;
  pending: boolean = false;
  phase: string = 'connecting';
  jpeg: string = '';
  streaming: boolean = false;
  videoPath: string = '';
  videoSettings: boolean = false;
  systemAudio: boolean = false;
  turn: boolean = false;
  routing: boolean = false;
  directFailure: boolean = false;
}

export type DesktopRpc = (request: Record<string, Object>, timeout: number,
  current: () => boolean) => Promise<Object | undefined>;

export function desktopError(cause: string): string {
  if (cause.includes('DESKTOP_PRIVACY_TIMEOUT')) return 'privacyStartTimeout';
  if (cause.includes('DESKTOP_PRIVACY_UNAVAILABLE')) return 'privacyStartFailed';
  if (cause.includes('DESKTOP_DISABLED')) return 'disabled';
  if (cause.includes('CHANNEL_NOT_ALLOWED')) return 'update';
  if (cause.includes('DESKTOP_SCREEN_PERMISSION_REQUIRED')) return 'capture';
  if (cause.includes('DESKTOP_DISPLAY_MISSING')) return 'missing';
  if (cause.includes('DESKTOP_LEASE_EXPIRED')) return 'expired';
  if (cause.includes('DESKTOP_BUSY')) return 'busy';
  if (cause.includes('DESKTOP_INPUT')) return 'permission';
  if (cause.includes('REMOTE_DISABLED') || cause.includes('ACCESS_REVOKED')) return 'revoked';
  return 'lost';
}

export function desktopPoint(value: number): number { return Math.min(1, Math.max(0, value)); }

export class DesktopSession {
  state = new DesktopState();
  private request: DesktopRpc;
  private publish: (state: DesktopState) => void;
  private generation: number = 0;
  private lease: string = '';
  private sequence: number = 0;
  private inputChain: Promise<void> = Promise.resolve();
  private frames: number = -1;
  private heartbeat: number = -1;
  private idle: number = -1;
  private minutes: number = 5;
  private caps?: Record<string, Object>;
  readPrivacy: () => Promise<boolean> = async (): Promise<boolean> => true;
  private quality: string = 'auto';
  private fps: number = 30;
  private audio: boolean = false;
  private route: string = 'auto';
  onVideo?: (config?: Record<string, Object>) => void;
  private hostIdle: boolean = false;
  private idleLock: boolean = false;
  private controlEpoch: number = 0;
  private x: number = 0.5;
  private y: number = 0.5;

  constructor(request: DesktopRpc, publish: (state: DesktopState) => void) {
    this.request = request;
    this.publish = publish;
  }

  private async invoke(epoch: number, request: Record<string, Object>): Promise<Record<string, Object>> {
    const op = request['op'];
    if (op !== 'start' && op !== 'capabilities') request['lease'] = this.lease;
    if (op === 'start' || op === 'heartbeat') {
      request['lockOnExit'] = false;
      if (this.idleLock) request['idleTimeoutMinutes'] = this.minutes;
    }
    return recordOrEmpty(await this.request(request, op === 'heartbeat' ? 5000 : 30000,
      (): boolean => this.generation === epoch));
  }

  async connect(displayId: string = ''): Promise<void> {
    const closing = this.stop('connecting');
    const epoch = this.generation;
    try {
      await closing;
      if (epoch !== this.generation) return;
      const caps = await this.invoke(epoch, { 'op': 'capabilities' });
      if (epoch !== this.generation) return;
      if (caps['version'] !== 1) throw new Error('CHANNEL_NOT_ALLOWED');
      if (!caps['enabled']) throw new Error('DESKTOP_DISABLED');
      if (!Array.isArray(caps['displays'])) throw new Error('DESKTOP_DISPLAY_MISSING');
      const displays = caps['displays'] as DesktopDisplay[];
      const display = displays.find((row: DesktopDisplay): boolean => row.id === displayId) ?? displays[0];
      if (!display) throw new Error('DESKTOP_DISPLAY_MISSING');
      this.hostIdle = caps['hostIdle'] === true;
      this.idleLock = caps['idleLock'] === true;
      const start: Record<string, Object> = { 'op': 'start', 'displayId': display.id };
      if (caps['autoControl'] && caps['canControl']) start['control'] = true;
      this.state.windows = caps['platform'] === 'win32';
      this.state.privacySupported = this.state.windows && caps['privacyScreen'] === true && caps['privacyScreenOnStart'] === true;
      const privacy = this.state.windows && await this.readPrivacy();
      if (epoch !== this.generation) return;
      if (privacy) {
        if (!start['control'] || !this.state.privacySupported) {
          await this.stop('privacyUnsupported');
          return;
        }
        start['privacyScreenOnStart'] = true;
        this.state.phase = 'privacyStarting';
        this.publish(this.state);
      }
      const result = await this.startLease(epoch, start, privacy);
      const lease = readStr(result, 'lease');
      if (epoch !== this.generation) { if (lease) await this.closeLease(lease); return; }
      if (privacy && (result['privacyActive'] !== true || result['controlling'] !== true || !lease
        || (result['display'] as DesktopDisplay)?.id !== display.id || result['window'] || result['screen'])) {
        if (lease) void this.closeLease(lease);
        throw new Error('DESKTOP_PRIVACY_UNAVAILABLE');
      }
      this.state.privacy = privacy;
      if (!lease) throw new Error('DESKTOP_LEASE_EXPIRED');
      this.lease = lease;
      this.state.displays = displays;
      this.state.display = result['display'] as DesktopDisplay;
      this.state.canControl = caps['canControl'] === true;
      this.state.controlling = result['controlling'] === true;
      this.state.clipboard = caps['clipboardText'] === true;
      this.caps = caps;
      this.state.videoSettings = caps['videoSettings'] === true;
      this.state.systemAudio = caps['systemAudio'] === true;
      this.state.routing = caps['iceTransportPolicy'] === true;
      this.state.phase = 'waiting';
      this.publish(this.state);
      this.touch();
      let frameBusy = false;
      let pingBusy = false;
      const frame = async (): Promise<void> => {
        if (this.state.streaming || this.state.phase === 'reconnecting' || frameBusy || epoch !== this.generation) return;
        frameBusy = true;
        try {
          const response = await this.invoke(epoch, { 'op': 'frame' });
          if (epoch !== this.generation || this.state.streaming || this.state.phase === 'reconnecting') return;
          const jpeg = readStr(response, 'jpeg');
          if (jpeg && jpeg.length <= 240000) {
            this.state.jpeg = 'data:image/jpeg;base64,' + jpeg;
            this.state.phase = '';
            this.publish(this.state);
          }
        } catch (e) { if (epoch === this.generation) void this.stop(desktopError(String(e))); }
        finally { frameBusy = false; }
      };
      this.frames = setInterval(() => { void frame(); }, 350);
      this.heartbeat = setInterval(async (): Promise<void> => {
        if (pingBusy || epoch !== this.generation) return;
        pingBusy = true;
        const control = this.controlEpoch;
        try {
          const ping = await this.invoke(epoch, { 'op': 'heartbeat' });
          if (epoch === this.generation && privacy && ping['controlling'] !== true) {
            void this.stop('privacyStartFailed');
            return;
          }
          if (epoch === this.generation && control === this.controlEpoch && !this.state.pending &&
            this.state.controlling && ping['controlling'] === false) this.setControl(false);
        } catch (e) {
          if (epoch === this.generation && (privacy || !String(e).includes('INVOKE_TIMEOUT'))) void this.stop(desktopError(String(e)));
        } finally { pingBusy = false; }
      }, 3000);
      void frame();
      this.configureVideo(this.quality, this.fps, this.audio, this.route);
    } catch (e) { if (epoch === this.generation) void this.stop(desktopError(String(e))); }
  }

  private async startLease(epoch: number, start: Record<string, Object>, privacy: boolean): Promise<Record<string, Object>> {
    const request = this.invoke(epoch, start);
    if (!privacy) return request;
    let timer = -1;
    return new Promise<Record<string, Object>>((resolve, reject) => {
      timer = setTimeout((): void => {
        timer = -1;
        reject(new Error('DESKTOP_PRIVACY_TIMEOUT'));
      }, 12000);
      request.then((result: Record<string, Object>): void => {
        if (timer === -1) {
          const lease = readStr(result, 'lease');
          if (lease) void this.closeLease(lease);
          return;
        }
        clearTimeout(timer);
        resolve(result);
      }, (error: Error): void => {
        clearTimeout(timer);
        reject(error);
      });
    });
  }

  videoReconnecting(): void {
    if (!this.lease) return;
    this.controlEpoch++;
    this.state.streaming = false;
    this.state.videoPath = '';
    this.state.jpeg = '';
    this.state.phase = 'reconnecting';
    this.publish(this.state);
  }

  configureVideo(quality: string, fps: number, audio: boolean, route: string): void {
    this.quality = quality; this.fps = fps; this.audio = audio; this.route = route;
    if (!this.lease || !this.caps) return;
    this.videoActive(false, false);
    const lease: Record<string, Object> = { 'lease': this.lease, 'display': this.state.display };
    const settings: Record<string, Object> = { 'quality': quality, 'fps': fps, 'audio': audio && this.state.systemAudio };
    this.onVideo?.({ 'type': 'init', 'lease': lease, 'caps': this.caps, 'settings': settings,
      'route': this.state.routing ? route : 'auto', 'privacyActive': this.state.privacy });
  }

  videoActive(active: boolean, directFailed?: boolean): void {
    if (!this.lease) return;
    const failure = !active && this.route === 'direct' && (directFailed ?? this.state.directFailure);
    if (this.state.streaming === active && this.state.phase !== 'reconnecting' && failure === this.state.directFailure) return;
    this.state.directFailure = failure;
    this.state.streaming = active;
    this.state.jpeg = '';
    if (!active) {
      this.controlEpoch++;
      this.state.videoPath = '';
      this.state.phase = 'waiting';
    }
    else this.state.phase = '';
    this.publish(this.state);
  }

  videoPath(path: string): void {
    if (!this.lease || this.state.videoPath === path) return;
    this.state.videoPath = path;
    this.publish(this.state);
  }

  turnAvailable(value: boolean): void {
    if (!this.lease || this.state.turn === value) return;
    this.state.turn = value;
    this.publish(this.state);
  }

  async signal(message: Record<string, Object>): Promise<Object | undefined> {
    const op = message['op'];
    const epoch = this.generation;
    if (!this.lease || message['lease'] !== this.lease || (op !== 'offer' && op !== 'ice')) throw new Error('DESKTOP_VIDEO_STOPPED');
    return this.request(message, op === 'offer' ? 59000 : 30000, (): boolean => epoch === this.generation);
  }

  touch(minutes: number = this.minutes): void {
    this.minutes = minutes;
    clearTimeout(this.idle);
    if (this.lease && minutes && !this.hostIdle) {
      this.idle = setTimeout(() => { void this.stop('idle'); }, minutes * 60000);
    }
  }

  private setControl(value: boolean): void {
    this.controlEpoch++;
    this.state.controlling = value;
    this.state.pending = false;
    this.publish(this.state);
  }

  async toggleControl(): Promise<void> {
    if (!this.lease || this.state.privacy || this.state.phase === 'reconnecting' || !this.state.canControl || this.state.pending) return;
    const epoch = this.generation;
    this.touch();
    this.state.pending = true;
    this.publish(this.state);
    try {
      const response = await this.invoke(epoch, { 'op': 'control', 'enabled': !this.state.controlling });
      if (epoch === this.generation) this.setControl(response['controlling'] === true);
    } catch (e) { if (epoch === this.generation) void this.stop(desktopError(String(e))); }
  }

  private input(events: Record<string, Object>[]): void {
    if (!this.lease || this.state.phase || !this.state.controlling || this.state.pending) return;
    const epoch = this.generation, control = this.controlEpoch;
    this.touch();
    this.inputChain = this.inputChain.then(async (): Promise<void> => {
      if (epoch !== this.generation || control !== this.controlEpoch || this.state.pending) return;
      try {
        await this.invoke(epoch, { 'op': 'input', 'sequence': ++this.sequence, 'events': events });
      } catch (e) {
        if (epoch !== this.generation || control !== this.controlEpoch) return;
        if (String(e).includes('DESKTOP_INPUT_YIELDED') && !this.state.privacy) this.setControl(false);
        else void this.stop(desktopError(String(e)));
      }
    });
  }

  move(dx: number, dy: number): void {
    if (this.state.phase) return;
    this.x = desktopPoint(this.x + dx);
    this.y = desktopPoint(this.y + dy);
    this.input([{ 'kind': 'move', 'x': this.x, 'y': this.y }]);
  }

  click(button: number): void {
    this.input([{ 'kind': 'button', 'x': this.x, 'y': this.y, 'button': button, 'down': true },
      { 'kind': 'button', 'x': this.x, 'y': this.y, 'button': button, 'down': false }]);
  }

  scroll(dy: number): void { this.input([{ 'kind': 'scroll', 'dx': 0, 'dy': Math.max(-2000, Math.min(2000, dy)) }]); }

  key(code: string): void {
    this.input([{ 'kind': 'key', 'code': code, 'down': true }, { 'kind': 'key', 'code': code, 'down': false }]);
  }

  text(value: string): void { if (value && value.length <= 4096) this.input([{ 'kind': 'text', 'text': value }]); }

  async clipboard(paste: boolean, text: string = ''): Promise<string> {
    if (!this.lease || this.state.phase || !this.state.controlling || !this.state.clipboard) throw new Error('CLIPBOARD_DISABLED');
    this.touch();
    const epoch = this.generation;
    const request: Record<string, Object> = { 'op': 'clipboard', 'action': paste ? 'paste' : 'copy' };
    if (paste) {
      if (!text || text.length > 16384) throw new Error('CLIPBOARD_INVALID');
      request['text'] = text;
    }
    const response = await this.invoke(epoch, request);
    const result = readStr(response, 'text');
    if (epoch !== this.generation || (!paste && (!result || result.length > 16384))) throw new Error('CLIPBOARD_INVALID');
    return result;
  }

  private async closeLease(lease: string): Promise<void> {
    await this.request({ 'op': 'stop', 'lease': lease }, 5000, (): boolean => true).catch((): void => {});
  }

  async stop(reason: string = 'disconnected'): Promise<void> {
    this.generation++;
    clearInterval(this.heartbeat);
    clearInterval(this.frames);
    clearTimeout(this.idle);
    const lease = this.lease;
    this.lease = '';
    this.caps = undefined;
    this.onVideo?.();
    this.inputChain = Promise.resolve();
    this.state = new DesktopState();
    this.state.phase = reason;
    this.publish(this.state);
    if (lease) await this.closeLease(lease);
  }
}
