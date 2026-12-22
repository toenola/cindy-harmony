import { describe, expect, it } from '@ohos/hypium';
import { ReplySegment } from '../main/ets/core/voice-call/ReplyReadAloud';
import { remoteVoiceExitIntent } from '../main/ets/core/voice-call/VoiceExitIntent';
import { VoiceAudioOwner } from '../main/ets/core/voice-call/VoiceAudioOwner';

import { VoiceCallAudio } from '../main/ets/core/voice-call/DuplexAudio';
import { VoiceCallController, VoiceCallDevices, VoiceTarget } from '../main/ets/core/voice-call/VoiceCallController';

class GatedCallAudio implements VoiceCallAudio {
  starts: number = 0;
  closes: number = 0;
  finish: () => void = (): void => {};
  private onStart: () => void = (): void => {};
  started: Promise<void> = new Promise<void>((resolve) => { this.onStart = (): void => resolve(); });

  start(_send: (data: ArrayBuffer) => void): Promise<void> {
    this.starts++;
    this.onStart();
    return new Promise<void>((resolve) => { this.finish = (): void => resolve(); });
  }

  play(_id: string, _pcm: Uint8Array, _rate: number, _done: boolean): Promise<void> { return Promise.resolve(); }
  interrupt(): Record<string, Object> | undefined { return undefined; }
  close(): void { this.closes++; }
}

class VoiceStartupDevices extends VoiceCallDevices {
  capture: GatedCallAudio = new GatedCallAudio();
  timers: Map<number, () => void> = new Map();
  private delays: Map<number, number> = new Map();
  permission: Promise<boolean> = Promise.resolve(true);
  private onPermissionRequested: () => void = (): void => {};
  permissionRequested: Promise<void> = new Promise<void>((resolve) => {
    this.onPermissionRequested = (): void => resolve();
  });
  private id: number = 0;

  audio(_call: boolean, _onInterrupt: () => void): VoiceCallAudio { return this.capture; }
  requestPermission(): Promise<boolean> {
    this.onPermissionRequested();
    return this.permission;
  }

  schedule(handler: () => void, delay: number): number {
    const id = ++this.id;
    this.timers.set(id, handler);
    this.delays.set(delay, id);
    return id;
  }

  cancel(id: number): void { this.timers.delete(id); }

  fire(delay: number): void {
    const id = this.delays.get(delay) ?? -1;
    const handler = this.timers.get(id);
    if (handler === undefined) throw new Error('missing timer: ' + delay);
    this.timers.delete(id);
    handler();
  }
}

class VoiceStartupFixture {
  devices: VoiceStartupDevices = new VoiceStartupDevices();
  calls: string[] = [];
  controller: VoiceCallController = new VoiceCallController(
    (_device: string, request: Record<string, Object>, _timeout: number): Promise<Record<string, Object>> => {
      this.calls.push(String(request['op']));
      const result: Record<string, Object> = { 'openingGreeting': true };
      return Promise.resolve(result);
    }, this.devices);
}

export default function voiceCallTests(): void {
  describe('VoiceCall', () => {
    it('heartbeats during pending audio startup and ends on the 60-second deadline', 0, async (): Promise<void> => {
      const f = new VoiceStartupFixture();
      const startup = f.controller.start(new VoiceTarget(), null);
      await f.devices.capture.started;
      expect(f.controller.state.phase).assertEqual('starting');
      f.devices.fire(15000);
      expect(f.calls.join(',')).assertEqual('start,ping');
      f.devices.fire(60000);
      await startup;
      expect(f.controller.state.phase).assertEqual('error');
      expect(f.devices.capture.closes).assertEqual(1);
      expect(f.calls.join(',')).assertEqual('start,ping,end');
      f.devices.capture.finish();
      await Promise.resolve();
      expect(f.controller.state.phase).assertEqual('error');
      expect(f.devices.timers.size).assertEqual(0);
    });

    it('cancels audio and the remote call independently of a late startup result', 0, async (): Promise<void> => {
      const f = new VoiceStartupFixture();
      const startup = f.controller.start(new VoiceTarget(), null);
      await f.devices.capture.started;
      await f.controller.end();
      await startup;
      f.devices.capture.finish();
      await Promise.resolve();
      expect(f.controller.state.phase).assertEqual('idle');
      expect(f.devices.capture.closes).assertEqual(1);
      expect(f.devices.timers.size).assertEqual(0);
      expect(f.calls.join(',')).assertEqual('start,end');
    });

    it('does not contact the host when microphone permission is denied', 0, async (): Promise<void> => {
      const f = new VoiceStartupFixture();
      f.devices.permission = Promise.resolve(false);
      await f.controller.start(new VoiceTarget(), null);
      expect(f.controller.state.phase).assertEqual('error');
      expect(f.devices.capture.starts).assertEqual(0);
      expect(f.devices.timers.size).assertEqual(0);
      expect(f.calls.length).assertEqual(0);
    });

    it('ignores microphone approval received after cancellation', 0, async (): Promise<void> => {
      const f = new VoiceStartupFixture();
      let allow: () => void = (): void => {};
      f.devices.permission = new Promise<boolean>((resolve) => { allow = (): void => resolve(true); });
      const startup = f.controller.start(new VoiceTarget(), null);
      await f.devices.permissionRequested;
      expect(f.devices.timers.size).assertEqual(0);
      await f.controller.end();
      allow();
      await startup;
      expect(f.controller.state.phase).assertEqual('idle');
      expect(f.devices.capture.starts).assertEqual(0);
      expect(f.devices.timers.size).assertEqual(0);
      expect(f.calls.length).assertEqual(0);
    });

    it('reply_waits_for_last_chunk_and_preserves_pcm', 0, () => {
      const segment = new ReplySegment();
      expect(segment.append(0, new Uint8Array([1, 2]), false) === undefined).assertTrue();
      expect(segment.append(1, new Uint8Array([3, 4]), true)?.join(',')).assertEqual('1,2,3,4');
    });
    it('reply_rejects_missing_frame_and_half_sample', 0, () => {
      let count = 0;
      try { new ReplySegment().append(1, new Uint8Array([1, 2]), true); } catch (_) { count++; }
      try { new ReplySegment().append(0, new Uint8Array([1]), true); } catch (_) { count++; }
      expect(count).assertEqual(2);
    });
    it('stale_owner_cannot_release_current_recording', 0, () => {
      const a = new ReplySegment(), b = new ReplySegment();
      expect(VoiceAudioOwner.acquire(a)).assertTrue();
      VoiceAudioOwner.release(b);
      expect(VoiceAudioOwner.acquire(b)).assertFalse();
      VoiceAudioOwner.release(a);
    });
    it('voice_exit_requires_standalone_phrase', 0, () => {
      expect(remoteVoiceExitIntent('挂断。')).assertEqual('command');
      expect(remoteVoiceExitIntent('Good bye!')).assertEqual('farewell');
      expect(remoteVoiceExitIntent('先别挂断') === null).assertTrue();
    });
  });
}
