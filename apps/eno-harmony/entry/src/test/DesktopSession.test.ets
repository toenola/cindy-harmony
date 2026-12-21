import { describe, expect, it } from '@ohos/hypium';
import { DesktopSession, DesktopState, desktopPoint } from '../main/ets/core/device-link/DesktopSession';
import { QuickActions, quickPriority, quickRequest } from '../main/ets/core/shortcuts/QuickAction';

class DesktopHost {
  calls: string[] = [];
  enabled: boolean = true;

  async invoke(request: Record<string, Object>): Promise<Object> {
    const op = request['op'] as string;
    this.calls.push(op);
    const display: Record<string, Object> = { 'id': 'one', 'name': 'Screen', 'width': 800, 'height': 600 };
    const result: Record<string, Object> = {};
    if (op === 'capabilities') {
      result['enabled'] = this.enabled; result['version'] = 1; result['displays'] = [display];
      result['canControl'] = true;
      result['iceTransportPolicy'] = true;
    }
    if (op === 'start') { result['lease'] = 'active'; result['display'] = display; }
    if (op === 'control') result['controlling'] = request['enabled'];
    if (op === 'frame') result['jpeg'] = 'AQID';
    return result;
  }

  session(): DesktopSession {
    return new DesktopSession((request: Record<string, Object>) => this.invoke(request), (_state: DesktopState): void => {});
  }
}

export default function desktopTests(): void {
  describe('DesktopSession', () => {
    it('missing_display_list_reports_missing_screen_before_capture', 0, async () => {
      const session = new DesktopSession(async (): Promise<Object> => {
        const caps: Record<string, Object> = { 'enabled': true, 'version': 1 };
        return caps;
      }, (_state: DesktopState): void => {});
      await session.connect();
      expect(session.state.phase).assertEqual('missing');
    });
    it('disabled_host_never_starts_capture', 0, async () => {
      const host = new DesktopHost();
      host.enabled = false;
      const session = host.session();
      await session.connect();
      expect(host.calls.join(',')).assertEqual('capabilities');
      expect(session.state.phase).assertEqual('disabled');
    });
    it('only_send_input_after_control_and_clear_picture_on_stop', 0, async () => {
      const host = new DesktopHost();
      const session = host.session();
      await session.connect();
      session.click(0);
      await session.toggleControl();
      expect(host.calls.includes('input')).assertFalse();
      expect(session.state.jpeg).assertEqual('data:image/jpeg;base64,AQID');
      session.key('Enter');
      await Promise.resolve();
      await session.stop();
      expect(host.calls.join(',')).assertEqual('capabilities,start,frame,control,input,stop');
      expect(session.state.jpeg).assertEqual('');
      expect(desktopPoint(1.5)).assertEqual(1);
      expect(desktopPoint(-1)).assertEqual(0);
    });
    it('reconnecting_discards_the_last_frame_and_in_flight_input_until_video_returns', 0, async () => {
      const host = new DesktopHost();
      const session = host.session();
      await session.connect();
      session.videoActive(true);
      await session.toggleControl();
      session.key('Enter');
      session.videoReconnecting();
      session.key('Escape');
      await Promise.resolve();
      expect(session.state.phase).assertEqual('reconnecting');
      expect(session.state.jpeg).assertEqual('');
      expect(host.calls.includes('input')).assertFalse();
      session.videoActive(true);
      session.key('Enter');
      await new Promise<void>((resolve) => { setTimeout(resolve, 0); });
      expect(host.calls.filter((op: string): boolean => op === 'input').length).assertEqual(1);
      await session.stop();
    });
    it('heartbeat_timeout_stops_only_the_private_windows_lease', 0, async () => {
      await Promise.all([true, false].map(async (privacy: boolean): Promise<void> => {
        const host = new DesktopHost();
        let heartbeat: () => void = (): void => {};
        const received = new Promise<void>((resolve) => { heartbeat = resolve; });
        const session = new DesktopSession(async (request: Record<string, Object>): Promise<Object> => {
          if (request['op'] === 'heartbeat') {
            heartbeat();
            throw new Error('INVOKE_TIMEOUT');
          }
          const result = await host.invoke(request) as Record<string, Object>;
          if (request['op'] === 'capabilities') {
            result['platform'] = 'win32';
            result['autoControl'] = true;
            result['privacyScreen'] = true;
            result['privacyScreenOnStart'] = true;
          }
          if (request['op'] === 'start') {
            result['controlling'] = true;
            result['privacyActive'] = privacy;
          }
          return result;
        }, (_state: DesktopState): void => {});
        session.readPrivacy = async (): Promise<boolean> => privacy;
        try {
          await session.connect();
          session.videoActive(true);
          expect(session.state.controlling).assertTrue();
          await received;
          await new Promise<void>((resolve) => { setTimeout(resolve, 0); });
          expect(host.calls.includes('stop')).assertEqual(privacy);
          expect(session.state.streaming).assertEqual(!privacy);
          expect(session.state.controlling).assertEqual(!privacy);
        } finally { await session.stop(); }
      }));
    });
    it('windows_without_privacy_on_start_explains_the_risk_before_any_capture', 0, async () => {
      const host = new DesktopHost();
      const session = new DesktopSession(async (request: Record<string, Object>): Promise<Object> => {
        const result = await host.invoke(request) as Record<string, Object>;
        result['platform'] = 'win32';
        result['autoControl'] = true;
        result['privacyScreen'] = true;
        return result;
      }, (_state: DesktopState): void => {});
      await session.connect();
      expect(host.calls.join(',')).assertEqual('capabilities');
      expect(session.state.phase).assertEqual('privacyUnsupported');
    });
    it('windows_privacy_requires_a_confirmed_private_lease_before_capture', 0, async () => {
      const host = new DesktopHost();
      const session = new DesktopSession(async (request: Record<string, Object>): Promise<Object> => {
        const result = await host.invoke(request) as Record<string, Object>;
        if (request['op'] === 'capabilities') {
          result['platform'] = 'win32';
          result['autoControl'] = true;
          result['privacyScreen'] = true;
          result['privacyScreenOnStart'] = true;
        }
        if (request['op'] === 'start') {
          expect(request['privacyScreenOnStart']).assertTrue();
          result['controlling'] = true;
          result['privacyActive'] = false;
        }
        return result;
      }, (_state: DesktopState): void => {});
      await session.connect();
      expect(session.state.phase).assertEqual('privacyStartFailed');
      expect(host.calls.join(',')).assertEqual('capabilities,start,stop');
    });
    it('stop_late_lease_without_requesting_a_frame', 0, async () => {
      const host = new DesktopHost();
      let session: DesktopSession;
      session = new DesktopSession(async (request: Record<string, Object>): Promise<Object> => {
        if (request['op'] === 'start') await session.stop();
        return host.invoke(request);
      }, (_state: DesktopState): void => {});
      await session.connect();
      expect(host.calls.join(',')).assertEqual('capabilities,start,stop');
      expect(session.state.jpeg).assertEqual('');
    });
    it('video_requires_active_lease_and_never_tunnels_input', 0, async () => {
      const host = new DesktopHost();
      const session = host.session();
      await session.connect();
      let refused = 0;
      try { await session.signal({ 'op': 'input', 'lease': 'active' }); } catch (_) { refused++; }
      try { await session.signal({ 'op': 'ice', 'lease': 'other' }); } catch (_) { refused++; }
      expect(refused).assertEqual(2);
      await session.signal({ 'op': 'offer', 'lease': 'active', 'sdp': 'offer' });
      expect(host.calls.includes('offer')).assertTrue();
      session.videoActive(true);
      expect(session.state.streaming).assertTrue();
      session.videoActive(false);
      expect(session.state.streaming).assertFalse();
      await session.stop();
      session.videoActive(true);
      expect(session.state.streaming).assertFalse();
    });
    it('keeps the direct-only failure visible until video returns or the route is changed', 0, async () => {
      const host = new DesktopHost();
      const session = host.session();
      const routes: string[] = [];
      session.onVideo = (config?: Record<string, Object>): void => { if (config) routes.push(config['route'] as string); };
      try {
        await session.connect();
        session.configureVideo('auto', 30, false, 'preferDirect');
        session.videoActive(false, true);
        expect(session.state.directFailure).assertFalse();
        session.configureVideo('auto', 30, false, 'direct');
        session.videoActive(false, true);
        expect(session.state.directFailure).assertTrue();
        session.videoActive(false);
        expect(session.state.directFailure).assertTrue();
        session.configureVideo('auto', 30, false, 'auto');
        expect(session.state.directFailure).assertFalse();
        expect(routes.join(',')).assertEqual('auto,preferDirect,direct,auto');
      } finally { await session.stop(); }
    });
    it('quick_requests_only_accept_navigation_and_are_consumed_once', 0, () => {
      expect(quickRequest('send', '1') === undefined).assertTrue();
      QuickActions.accept('open', '123');
      expect(QuickActions.take()?.formId).assertEqual('123');
      expect(QuickActions.take() === undefined).assertTrue();
      expect(quickPriority('completed', false)).assertEqual(0);
      expect(quickPriority('needs-interaction', false) > quickPriority('error', true)).assertTrue();
      expect(quickPriority('error', true) > quickPriority('running', false)).assertTrue();
    });
  });
}
