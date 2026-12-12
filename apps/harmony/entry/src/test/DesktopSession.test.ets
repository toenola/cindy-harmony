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
