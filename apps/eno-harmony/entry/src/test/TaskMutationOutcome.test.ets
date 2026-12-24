import { describe, expect, it } from '@ohos/hypium';
import { DlClient, DlClientOptions, DlInvokeOptions } from '../main/ets/core/device-link/DlClient';
import { DlError, Envelope, PresenceSnapshot } from '../main/ets/core/device-link/DlProtocol';
import { TaskStore, SessionMetaPatch } from '../main/ets/core/tasks/TaskStore';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';

// Unit: real store and invoke-result envelope, fake client only. Covers wrapped archive
// refusals, missing deletion receipts and authorization changes without touching real data.
class MutationClient extends DlClient {
  calls: string[] = [];
  write: string = '{"ok":true,"result":null}';
  read: string = '{"ok":true,"result":{"id":"task","status":"deleted"}}';
  lostWrite: boolean = false;
  afterSend: () => void = (): void => {};
  constructor() { super(new DlClientOptions()); }
  async invoke(_device: string, options: DlInvokeOptions): Promise<Envelope> {
    options.preSend?.();
    this.calls.push(options.channel);
    const env = new Envelope();
    env.kind = 'invoke-result';
    const write = options.channel === 'local-db:sessions:patch-meta';
    if (!write && (options.timeoutMs !== 12000 || options.args.length !== 1 || options.args[0] !== 'task')) {
      throw new Error('Unexpected status arguments');
    }
    if (write) this.afterSend();
    if (write && this.lostWrite) throw new DlError('TIMEOUT', '', true);
    env.payload = JSON.parse(write ? this.write : this.read) as Object;
    return env;
  }
}

class OrdinaryListClient extends DlClient {
  constructor() { super(new DlClientOptions()); }
  async invoke(_device: string, options: DlInvokeOptions): Promise<Envelope> {
    const env = new Envelope();
    env.kind = 'invoke-result';
    const result = options.channel === 'local-db:sessions:list'
      ? '{"ok":true,"result":[{"id":"task","status":"active","agentKind":"acp","providerId":"plugin:pi"}]}'
      : '{"ok":true,"result":[]}';
    env.payload = JSON.parse(result) as Object;
    return env;
  }
}

function seed(store: TaskStore, enabled: boolean = true): void {
  const peer = new PresenceSnapshot(); peer.deviceId = 'host'; peer.platform = 'darwin'; peer.online = true;
  peer.remoteControlKnown = true; peer.remoteControlEnabled = enabled;
  store.handlePresence(peer);
  const task = new RemoteSession(); task.id = 'task'; task.title = 'Fixture'; task.status = 'active';
  store.upsertSession('host', task);
}

export default function taskMutationOutcomeTests(): void {
  describe('TaskMutationOutcome', () => {
    it('ordinary snapshot preserves the open Pi plugin side chat and does not restore it after close', 0, async () => {
      const store = new TaskStore();
      store.attach(new OrdinaryListClient());
      seed(store);
      const draft = new RemoteSession();
      draft.id = 'child'; draft.parentSessionId = 'task'; draft.source = 'side-chat';
      draft.agentKind = 'acp'; draft.providerId = 'plugin:pi'; draft.status = 'active';
      draft.pendingLocalCreation = true;
      store.upsertSession('host', draft);
      expect(await store.loadSessions('host')).assertTrue();
      expect(store.findSessionById('child', 'host')?.pendingLocalCreation).assertTrue();
      draft.pendingLocalCreation = false;
      store.upsertSession('host', draft);
      expect(await store.loadSessions('host')).assertTrue();
      const ready = store.findSessionById('child', 'host');
      expect(ready?.parentSessionId).assertEqual('task');
      expect(ready?.source).assertEqual('side-chat');
      expect(ready?.pendingLocalCreation).assertFalse();
      store.removeLocalSession('host', 'child');
      expect(await store.loadSessions('host')).assertTrue();
      expect(store.findSessionById('child', 'host') === undefined).assertTrue();
    });

    it('unwraps a real IPC_ERROR archive refusal without moving the row', 0, async () => {
      const store = new TaskStore(), client = new MutationClient(); store.attach(client); seed(store);
      client.write = '{"ok":false,"error":{"code":"IPC_ERROR","message":"[PRECONDITION_FAILED] Task is still running or preparing to run and cannot be archived."}}';
      const patch = new SessionMetaPatch(); patch.status = 'archived';
      const result = await store.patchSessionOutcome('host', 'task', patch);
      expect(result.state).assertEqual('rejected');
      expect(result.code).assertEqual('ARCHIVE_RUNNING');
      expect(store.getSessions('host')[0].status).assertEqual('active');
      expect(client.calls.length).assertEqual(1);
    });
    it('sends one write and at most one scoped status read and requires the matching tombstone', 0, async () => {
      const replies: string[] = ['{"ok":true,"result":null}', '{"ok":true,"result":{"id":"other","status":"deleted"}}',
        '{"ok":false,"error":{"code":"CHANNEL_NOT_ALLOWED"}}', '{"ok":true,"result":{"id":"task","status":"deleted"}}'];
      for (let i = 0; i < replies.length; i++) {
        const store = new TaskStore(), client = new MutationClient(); store.attach(client); seed(store);
        client.lostWrite = true; client.read = replies[i];
        const patch = new SessionMetaPatch(); patch.status = 'deleted';
        const result = await store.patchSessionOutcome('host', 'task', patch);
        expect(result.state).assertEqual(i === 3 ? 'confirmed' : 'unknown');
        expect(store.getSessions('host').length).assertEqual(i === 3 ? 0 : 1);
        expect(client.calls.join(',')).assertEqual('local-db:sessions:patch-meta,local-db:sessions:delete-status:v1');
      }
    });
    it('never probes after authorization loss or mutates a replacement account from a late receipt', 0, async () => {
      const patch = new SessionMetaPatch(); patch.status = 'deleted';
      for (const code of ['ACCESS_REVOKED', 'REMOTE_DISABLED', 'PERMISSION_DENIED']) {
        const store = new TaskStore(), client = new MutationClient(); store.attach(client); seed(store);
        client.write = '{"ok":false,"error":{"code":"IPC_ERROR","message":"[' + code + ']"}}';
        expect((await store.patchSessionOutcome('host', 'task', patch)).state).assertEqual('unknown');
        expect(client.calls.length).assertEqual(1);
        expect(store.getSessions('host').length).assertEqual(1);
      }
      const store = new TaskStore(), client = new MutationClient(); store.attach(client); seed(store, false);
      expect((await store.patchSessionOutcome('host', 'task', patch)).state).assertEqual('rejected');
      expect(client.calls.length).assertEqual(0);
      seed(store);
      client.write = client.read;
      client.afterSend = (): void => { store.clearAll(); seed(store); };
      expect((await store.patchSessionOutcome('host', 'task', patch)).state).assertEqual('unknown');
      expect(client.calls.length).assertEqual(1);
      expect(store.getSessions('host').length).assertEqual(1);
    });
  });
}
