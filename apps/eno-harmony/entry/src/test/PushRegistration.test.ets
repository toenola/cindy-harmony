import { describe, expect, it } from '@ohos/hypium';
import { PushRegistration, PushRelay } from '../main/ets/core/notifications/PushRegistration';
import { taskCompletedPushDataFromWant, taskSessionDeepLink } from '../main/ets/core/notifications/TaskCompletionPushModels';
import { parseSessionDeepLink } from '../main/ets/core/navigation/SessionDeepLink';

const serviceKey = 'zo060cy2M-x7cMF4FKXHbs0CloUFDTRHRboFhw5YfVk';
const envelope = 'AS_lfaNHzWJDFSjarF-7KQcw__aEr8TPwu2QmV9Yyzt0AAAAAAAAAAAAAAAA_GIIhauqHMSNxEs5H8RGB1eQO4JS8mJ0mDBT-QrNpMmzddq60c4JGMPTR4q9uo21_9QQiihzZaTM6YfiNQ';

class RelayFixture {
  methods: string[] = [];
  records: string[] = [];
  signed: string = '';
  configured: boolean = true;
  failure: string = '';

  endpoint(scope: string = 'first'): PushRelay {
    const relay = new PushRelay((input: string): string => {
      const command = JSON.parse(input) as Record<string, string>;
      if (command['op'] === 'notificationKey') return '{"ok":true,"value":{"secret":"fixture-secret","encryptionKey":"fixture-public"}}';
      if (command['op'] === 'sign') {
        this.signed = command['text'];
        return '{"ok":true,"value":"signed"}';
      }
      return '{"ok":true,"value":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}';
    }, async (method: string, body: string): Promise<string> => {
      this.methods.push(method);
      this.records.push(body);
      if (this.failure) throw new Error(this.failure);
      return JSON.stringify({ notificationKeys: true, deliveryConfigured: this.configured });
    });
    relay.networkId = 'private:relay';
    relay.deviceId = 'phone';
    relay.scope = scope;
    relay.variant = 'cn';
    return relay;
  }
}

export default function pushRegistrationTests(): void {
  describe('HarmonyPushRegistration', () => {
    it('requires route, permission, token and key and signs the notification binding', 0, async () => {
      const host = new RelayFixture(), state = new PushRegistration();
      await state.sync(true, 'fixture', serviceKey);
      state.connect(host.endpoint());
      await state.sync(false, 'fixture', serviceKey);
      await state.sync(true, '', serviceKey);
      await state.sync(true, 'fixture', '');
      expect(host.methods.length).assertEqual(0);
      await Promise.all([state.sync(true, 'fixture', serviceKey), state.sync(true, 'fixture', serviceKey)]);
      expect(host.methods.join()).assertEqual('PUT');
      const record = JSON.parse(host.records[0]) as Record<string, Object>;
      expect(record['token']).assertEqual(envelope);
      expect(record['provider']).assertEqual('bridge');
      expect(record['apnsEnv'] === null).assertTrue();
      expect(host.signed).assertEqual('["cindy-agent-net/notification-key/2",2,"private:relay","phone","fixture-public"]');
    });
    it('keeps registration on reconnect, rotates the token and removes on clear, disable and logout', 0, async () => {
      const host = new RelayFixture(), state = new PushRegistration();
      state.connect(host.endpoint());
      await state.sync(true, 'one', serviceKey);
      state.offline();
      state.connect(host.endpoint());
      await state.sync(true, 'one', serviceKey);
      await state.sync(true, 'two', serviceKey);
      expect(host.methods.join()).assertEqual('PUT,PUT');
      expect(host.records[0] !== host.records[1]).assertTrue();
      await state.sync(true, 'two', '');
      await state.sync(true, 'two', serviceKey);
      await state.sync(false, '', serviceKey);
      await state.sync(true, 'two', serviceKey);
      await state.leave();
      await state.sync(true, 'two', serviceKey);
      expect(host.methods.join()).assertEqual('PUT,PUT,DELETE,PUT,DELETE,PUT,DELETE');
      state.connect(host.endpoint('second'));
      await state.sync(true, 'two', serviceKey);
      expect(host.methods.length).assertEqual(8);
    });
    it('reports relay rejection and missing delivery configuration', 0, async () => {
      const host = new RelayFixture(), state = new PushRegistration();
      host.failure = 'PROOF_INVALID';
      state.connect(host.endpoint());
      await state.sync(true, 'one', serviceKey);
      expect(state.error).assertEqual('PROOF_INVALID');
      host.failure = '';
      host.configured = false;
      await state.sync(true, 'two', serviceKey);
      expect(state.error).assertEqual('NOTIFICATION_PROVIDER_NOT_CONFIGURED');
      await state.leave();
      expect(host.methods.join()).assertEqual('PUT,PUT,DELETE');
    });
    it('routes a desktop group push to chat on the specified computer', 0, () => {
      const data = taskCompletedPushDataFromWant({ parameters: {
        'deepLink': '/companions/groups/%E7%BE%A4%201?deviceId=mac%3A1'
      } });
      expect(data!.group!.kind).assertEqual('chat');
      expect(data!.group!.deviceId).assertEqual('mac:1');
      expect(data!.group!.groupId).assertEqual('群 1');
      expect(taskCompletedPushDataFromWant({ parameters: {
        'deepLink': '/companions/groups/g-1?deviceId=d-1&deviceId=d-2'
      } }) === null).assertTrue();
    });
    it('routes bridge clicks to the named computer and retains legacy plugin clicks', 0, () => {
      const push = taskCompletedPushDataFromWant({ parameters: { 'deepLink': '/sessions/job%201?deviceId=mac%3A1&resourceKind=bot' } });
      const target = parseSessionDeepLink(taskSessionDeepLink(push!))!;
      expect(target.sessionId).assertEqual('job 1');
      expect(target.deviceId).assertEqual('mac:1');
      const old = taskCompletedPushDataFromWant({ parameters: { 'data': '{"type":"task_completed","version":1,"sessionId":"job 2"}' } });
      expect(taskSessionDeepLink(old!)).assertEqual('cindy://session/job%202');
    });
  });
}
