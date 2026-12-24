import { HostTurnTracker } from '../main/ets/core/messages/HostTurnTracker';
import { NewSessionAttachments } from '../main/ets/core/attachments/NewSessionAttachments';
import { ComposerImage } from '../main/ets/core/attachments/ComposerAttachmentItems';
import { applyRemoteSyncedDraftText, composerDocumentProjectedText, emptyComposerDocument, quoteNode } from '../main/ets/core/messages/ComposerDocument';
import { backgroundSendBudget } from '../main/ets/core/messages/BackgroundSendWindow';
import { InputOutboxFilePort, PersistentInputOutbox } from '../main/ets/core/messages/PersistentInputOutbox';
import { NewSessionCreationIntent } from '../main/ets/core/tasks/NewSessionCreationIntent';
import { describe, expect, it } from '@ohos/hypium';
import { registerScopedAttachments, rememberScopedUpload } from '../main/ets/core/attachments/ScopedAttachmentRoutes';
import { uploadImage, uploadDocument, deleteUpload, putAttachmentWithRetry } from '../main/ets/core/attachments/AttachmentUpload';
import { ImageAttachmentCandidate, RemoteImageRef } from '../main/ets/core/attachments/AttachmentModels';
import { sharedTaskHostPeerKey } from '../main/ets/core/shared-tasks/SharedTaskModels';
import { InputQueueStore } from '../main/ets/core/messages/InputQueueStore';
import { SerializedComposerDocument } from '../main/ets/core/messages/ComposerDocument';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { OwnedHostMedia, OwnedHostMediaPort } from '../main/ets/core/attachments/OwnedHostMedia';
import { RemoteMediaFetchResult } from '../main/ets/core/attachments/AttachmentModels';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { InteractionStore, AskUserDraft } from '../main/ets/core/interactions/InteractionStore';
import { DlClient, DlClientOptions, DlInvokeOptions } from '../main/ets/core/device-link/DlClient';
import { Envelope } from '../main/ets/core/device-link/DlProtocol';
import { WorktreeTargetUnavailable } from '../main/ets/core/tasks/NewSessionWorktree';
import { NewSessionCreationStore, NewSessionCreationParams } from '../main/ets/core/tasks/NewSessionCreationStore';
import { TaskStore } from '../main/ets/core/tasks/TaskStore';

class CreationOutboxFixture implements InputOutboxFilePort {
  private files: Map<string, string> = new Map();
  mkdir(_path: string): void {}
  list(path: string): string[] {
    const prefix = path + '/';
    return Array.from(this.files.keys()).filter((entry: string): boolean => entry.startsWith(prefix))
      .map((entry: string): string => entry.slice(prefix.length));
  }
  readText(path: string): string | undefined { return this.files.get(path); }
  writeAtomic(_temp: string, path: string, raw: string): void { this.files.set(path, raw); }
  unlink(path: string): void { this.files.delete(path); }
}

class CreationDispatchClient extends DlClient {
  started: boolean = false; wireCalls: number = 0;
  release: () => void = (): void => {};
  constructor() { super(new DlClientOptions()); }
  subscribe(_device: string, _topics: string[], _timeout: number = 0): Promise<Envelope> {
    const value = new Envelope(); value.payload = fixture('{"ok":true,"result":true}'); return Promise.resolve(value);
  }
  unsubscribe(device: string, topics: string[], timeout: number = 0): Promise<Envelope> { return this.subscribe(device, topics, timeout); }
  invoke(_device: string, options: DlInvokeOptions): Promise<Envelope> {
    this.started = true;
    return new Promise<Envelope>((resolve, reject) => {
      this.release = (): void => {
        try { options.preSend?.(); this.wireCalls++;
          const value = new Envelope(); value.payload = fixture('{"ok":true,"result":{"id":"creating"}}'); resolve(value);
        } catch (error) { reject(error); }
      };
    });
  }
}

class FirstMessageTimelineClient extends DlClient {
  atomic: boolean = false;
  inactive: string = '';
  requests: Record<string, Object>[] = [];
  creates: number = 0;
  enqueues: number = 0;
  createReply?: (value: Envelope) => void;
  enqueueReply?: (value: Envelope) => void;
  linkStatus: string = 'stopped';
  constructor() { super(new DlClientOptions()); }
  getStatus(_deviceId: string = ''): string { return this.linkStatus; }
  reply(json: string): Envelope {
    const envelope = new Envelope();
    envelope.payload = fixture(json);
    return envelope;
  }
  subscribe(_device: string, _topics: string[], _timeout: number = 0): Promise<Envelope> {
    return Promise.resolve(this.reply('{"ok":true}'));
  }
  unsubscribe(device: string, topics: string[], timeout: number = 0): Promise<Envelope> {
    return this.subscribe(device, topics, timeout);
  }
  invoke(_device: string, options: DlInvokeOptions): Promise<Envelope> {
    options.preSend?.();
    if (options.channel === 'maker:session:create-and-enqueue') {
      this.requests.push(options.args[0] as Record<string, Object>);
      if (this.inactive) return Promise.resolve(this.reply('{"ok":true,"result":{"sessionId":"timeline","status":"'
        + this.inactive + '","session":{"id":"timeline","workingDir":"/tree","status":"' + this.inactive + '"}}}'));
      if (this.atomic) return Promise.resolve(this.reply('{"ok":true,"result":{"sessionId":"timeline","status":"accepted","session":{"id":"timeline"},"projection":{"sessionId":"timeline","pendingQueue":[]}}}'));
      return Promise.resolve(this.reply('{"ok":false,"error":{"code":"UNKNOWN_CHANNEL","message":"legacy"}}'));
    }
    if (options.channel === 'maker:create-session') {
      this.creates++;
      return new Promise<Envelope>((resolve) => { this.createReply = resolve; });
    }
    if (options.channel === 'maker:input:enqueue') {
      this.enqueues++;
      return new Promise<Envelope>((resolve) => { this.enqueueReply = resolve; });
    }
    if (options.channel === 'local-db:sessions:get') {
      return Promise.resolve(this.reply('{"ok":true,"result":{"id":"timeline"}}'));
    }
    return Promise.reject(new Error('Unexpected timeline RPC: ' + options.channel));
  }
}

class CreationTopicClient extends FirstMessageTimelineClient {
  subscribeReply?: Promise<Envelope>;
  topics: string[] = [];
  getStatus(_device: string = ''): string { return 'online'; }
  subscribe(_device: string, topics: string[]): Promise<Envelope> {
    this.topics.push('+' + topics.join(','));
    return this.subscribeReply ?? Promise.resolve(this.reply('{"ok":true}'));
  }
  unsubscribe(_device: string, topics: string[]): Promise<Envelope> {
    this.topics.push('-' + topics.join(','));
    return Promise.resolve(this.reply('{"ok":true}'));
  }
}

async function timelineFlush(): Promise<void> {
  for (let step = 0; step < 40; step++) await Promise.resolve();
}

class PendingSnapshotClient extends DlClient {
  release: (value: Envelope) => void = (_value: Envelope): void => {};
  started: boolean = false;
  constructor() { super(new DlClientOptions()); }
  invoke(_device: string, _options: DlInvokeOptions): Promise<Envelope> {
    this.started = true; return new Promise<Envelope>((resolve) => { this.release = resolve; });
  }
}
function fixture(json: string): Record<string, Object> { return JSON.parse(json) as Record<string, Object>; }
function inlineMedia(): RemoteMediaFetchResult {
  const value = new RemoteMediaFetchResult(); value.mimeType = 'image/png'; value.inlineBase64 = 'eA=='; return value;
}

// Unit tier. Actual public upload/queue entry points, with only the external
// authenticated media service replaced. No disk, socket, timers or source scans.
// Missing coverage: root attachment routing and owner-directory reconciliation
// can regress independently of the sharing module's own transport tests.
export default function v139IntegrationTests(): void {
  describe('V139Integration', () => {
    it('uses one durable first message and consumes the atomic receipt', 0, async () => {
      const client = new FirstMessageTimelineClient();
      client.atomic = true;
      const queue = new InputQueueStore(new CreationOutboxFixture(), '/fixture');
      queue.setAccountScope('owner'); queue.attach(client);
      const store = new NewSessionCreationStore();
      store.attach(client, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {});
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline'; params.firstMessageClientId = 'first';
      params.firstMessageText = 'hello';
      const intent = new NewSessionCreationIntent();
      intent.session = params.session; intent.createOptions['id'] = 'timeline';
      params.intent = intent; params.createOptions = intent.createOptions;
      const first = new SerializedComposerDocument(); first.text = 'hello';
      queue.reserveDocument('host', params.session, first, [], [], 'first', JSON.stringify(intent));
      store.start(params);
      await timelineFlush();
      expect(client.requests.length).assertEqual(1);
      const message = client.requests[0]['firstMessage'] as Record<string, Object>;
      expect(message['clientId']).assertEqual('first');
      expect(message['durableDelivery']).assertTrue();
      expect(client.creates + client.enqueues).assertEqual(0);
      expect(store.getTask('timeline')).assertNull();
      expect(queue.hasPersistedDocument('host', 'timeline', 'first')).assertFalse();
      queue.clearAll();
    });

    it('settles precreated worktrees on deleted and archived receipts', 0, async () => {
      for (const status of ['deleted', 'archived']) {
        const client = new FirstMessageTimelineClient();
        client.inactive = status;
        const queue = new InputQueueStore(new CreationOutboxFixture(), '/fixture');
        queue.setAccountScope('owner'); queue.attach(client);
        const store = new NewSessionCreationStore();
        store.attach(client, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {});
        const params = new NewSessionCreationParams();
        params.deviceId = 'host'; params.session.id = 'timeline'; params.firstMessageClientId = 'first';
        params.firstMessageText = 'hello';
        const intent = new NewSessionCreationIntent();
        intent.session = params.session; intent.createOptions['id'] = 'timeline';
        params.intent = intent; params.createOptions = intent.createOptions;
        const settled: boolean[] = [];
        params.prepareWorktree = async (): Promise<string> => '/tree';
        params.finishWorktree = async (claimed: boolean): Promise<void> => { settled.push(claimed); };
        const first = new SerializedComposerDocument(); first.text = 'hello';
        queue.reserveDocument('host', params.session, first, [], [], 'first', JSON.stringify(intent));
        store.start(params);
        await timelineFlush();
        expect(client.requests.length).assertEqual(1);
        expect(settled.length).assertEqual(1);
        expect(settled[0]).assertEqual(status === 'archived');
        expect(store.getTask('timeline')).assertNull();
        queue.clearAll();
      }
    });

    it('keeps the last 64 replaced host runtimes and ignores a late completion', 0, () => {
      const tracker = new HostTurnTracker();
      const event = (i: number): Record<string, Object> => fixture('{"hostTurn":{"runtime":"r' + i + '","seq":1}}');
      for (let i = 0; i <= 65; i++) tracker.observe('task', 'status', event(i), true, false);
      expect(tracker.observe('task', 'done', event(1), false, true)).assertEqual('stale');
      expect(tracker.observe('task', 'status', event(65), true, false)).assertEqual('current');
      expect(tracker.observe('task', 'status', event(0), true, false)).assertEqual('replaced');
    });

    it('retains a local quote when reconnecting to a remote body', 0, () => {
      const document = emptyComposerDocument();
      document.nodes.push(quoteNode('quoted'));
      const merged = applyRemoteSyncedDraftText(document, 'body');
      expect(merged.nodes[0].type).assertEqual('quote');
      expect(composerDocumentProjectedText(merged)).assertEqual('body');
    });

    it('caps background work at the granted time and preserves the first send time after recovery', 0, () => {
      expect(backgroundSendBudget(-1)).assertEqual(0);
      expect(backgroundSendBudget(Number.NaN)).assertEqual(0);
      expect(backgroundSendBudget(8000)).assertEqual(8000);
      expect(backgroundSendBudget(180000)).assertEqual(25000);
      const files = new CreationOutboxFixture();
      const box = new PersistentInputOutbox(files);
      box.initFilesDir('/fixture'); box.setAccountScope('owner');
      const item = fixture('{"clientId":"id","text":"ok","persistedContent":"{}"}');
      box.put('host', 'session', item, false);
      box.put('host', 'session', item, true, false, '', false, 1234);
      box.put('host', 'session', item, true, false, '', false, 4567);
      const loaded = new PersistentInputOutbox(files);
      loaded.initFilesDir('/fixture'); loaded.setAccountScope('owner');
      expect(loaded.sendTime('host', 'session', 'id')).assertEqual(1234);
    });

    it('keeps deferred uploads ordered until both the host and attachment are ready', 0, async () => {
      const queue = new InputQueueStore(new CreationOutboxFixture(), '/fixture');
      const client = new FirstMessageTimelineClient();
      queue.setAccountScope('owner'); queue.attach(client);
      const session = new RemoteSession(); session.id = 'timeline'; session.workingDir = '/tree';
      const image = new ComposerImage(); image.uri = 'file://local';
      let release: () => void = (): void => {};
      image.uploadTask = new Promise<void>((resolve) => { release = resolve; });
      queue.adoptUploads('host', session, new SerializedComposerDocument(), 'first', new NewSessionAttachments('host', [image], []), true);
      const second = new SerializedComposerDocument(); second.text = 'after';
      queue.deferDocument('host', session, second, [], [], 'next');
      queue.enableDeferredDispatch('host', session);
      await timelineFlush();
      expect(client.enqueues).assertEqual(0);
      image.ref = new RemoteImageRef(); image.ref.url = 'sealed'; image.status = 'ready';
      release();
      await timelineFlush();
      expect(client.enqueues).assertEqual(1);
      expect(queue.getBubbles('timeline', 'host')[0].images[0].url).assertEqual('sealed');
      client.enqueueReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline","pendingQueue":[]}}'));
      await timelineFlush();
      expect(client.enqueues).assertEqual(2);
      queue.clearAll();
    });

    it('holds a pending image in the outbox until the original upload settles', 0, async () => {
      const queue = new InputQueueStore(new CreationOutboxFixture(), '/fixture');
      const client = new FirstMessageTimelineClient(); client.linkStatus = 'online';
      queue.setAccountScope('owner'); queue.attach(client);
      const session = new RemoteSession(); session.id = 'upload';
      const image = new ComposerImage(); image.uri = 'file://local'; image.status = 'uploading';
      let release: () => void = (): void => {};
      image.uploadTask = new Promise<void>((resolve) => { release = resolve; });
      const batch = new NewSessionAttachments('host', [image], []);
      queue.adoptUploads('host', session, new SerializedComposerDocument(), 'upload-id', batch);
      expect(queue.getBubbles(session.id, 'host')[0].phase).assertEqual('sending');
      image.ref = new RemoteImageRef(); image.ref.url = 'sealed'; image.status = 'ready';
      release();
      await timelineFlush();
      const bubbles = queue.getBubbles(session.id, 'host');
      expect(bubbles.length).assertEqual(1);
      expect(bubbles[0].images[0].url).assertEqual('sealed');
      queue.clearAll();
    });

    // Unit: switch away while a signed PUT fails; the old URL must not receive another body.
    it('does_not_repeat_a_signed_upload_after_the_original_route_is_retired', 0, async () => {
      let sent = 0;
      let current = true;
      let errorCode = '';
      try {
        await putAttachmentWithRetry(async (): Promise<number> => {
          sent += 1;
          current = false;
          throw new Error('connection lost');
        }, (): void => { if (!current) throw new Error('RELAY_ROUTE_CHANGED'); });
      } catch (e) {
        errorCode = e instanceof Error ? e.message : '';
      }
      expect(errorCode).assertEqual('RELAY_ROUTE_CHANGED');
      expect(sent).assertEqual(1);
    });

    // Unit tier: real creation producer + deferred final transport dispatch. A
    // relay replacement must revoke an old creation before its queue slot opens.
    it('cancelled_owner_creation_cannot_dispatch_after_the_owner_route_is_replaced', 0, async () => {
      const client = new CreationDispatchClient(), queue = new InputQueueStore(), messages = new MessageStore();
      const store = new NewSessionCreationStore();
      store.attach(client, new TaskStore(), queue, messages, async (): Promise<void> => {});
      const params = new NewSessionCreationParams(); params.deviceId = 'host'; params.session.id = 'creating';
      params.firstMessageClientId = 'original-input'; params.firstMessageText = 'one intent';
      store.start(params);
      for (let turn = 0; turn < 12; turn++) await Promise.resolve();
      expect(client.started).assertTrue(); store.clearAll(false); client.release();
      for (let turn = 0; turn < 12; turn++) await Promise.resolve();
      expect(client.wireCalls).assertEqual(0); expect(store.getTask('creating')).assertNull(); queue.clearAll();
    });
    // Unit, #13735/#13731: existing owner-replacement coverage does not model
    // detaching a page observer while the same task and first input are alive.
    it('keeps_failed_worktree_creation_held_until_cleanup_is_confirmed', 0, async () => {
      const client = new FirstMessageTimelineClient(), queue = new InputQueueStore();
      const store = new NewSessionCreationStore();
      store.attach(client, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {});
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline'; params.firstMessageClientId = 'first';
      params.prepareWorktree = async (): Promise<string> => { throw new WorktreeTargetUnavailable('not-git'); };
      params.finishWorktree = async (): Promise<void> => {};
      let cleanupConfirmed = false;
      params.discardWorktree = async (): Promise<void> => {
        if (!cleanupConfirmed) throw new Error('Cleanup not confirmed');
      };
      store.start(params);
      await timelineFlush();
      expect(store.getRecoveryPresentation('timeline').canUseProjectDirectory).assertTrue();
      expect(await store.useProjectDirectory('host', 'timeline')).assertFalse();
      expect(client.creates).assertEqual(0);
      cleanupConfirmed = true;
      expect(await store.useProjectDirectory('host', 'timeline')).assertTrue();
      await timelineFlush();
      expect(client.creates).assertEqual(1);
      store.clearAll(false);
      client.createReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline"}}'));
      await timelineFlush();
    });

    it('restores_the_same_creation_after_the_host_create_was_written_and_keeps_followers_behind_the_first_receipt',
      0, async (): Promise<void> => {
      const files = new CreationOutboxFixture();
      const initialClient = new FirstMessageTimelineClient();
      const queue = new InputQueueStore(files, '/fixture');
      queue.setAccountScope('route-a'); queue.attach(initialClient);
      const store = new NewSessionCreationStore();
      store.attach(initialClient, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {});
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline'; params.firstMessageClientId = 'first';
      params.firstMessageText = 'first';
      const intent = new NewSessionCreationIntent();
      intent.session = params.session; intent.createOptions['id'] = 'timeline';
      params.intent = intent; params.createOptions = intent.createOptions;
      const first = new SerializedComposerDocument(); first.text = 'first';
      queue.reserveDocument('host', params.session, first, [], [], 'first', JSON.stringify(intent));
      store.start(params);
      await timelineFlush();
      expect(initialClient.creates).assertEqual(1);
      const follower = new SerializedComposerDocument(); follower.text = 'second';
      queue.deferDocument('host', params.session, follower, [], [], 'second');

      const restoredQueue = new InputQueueStore(files, '/fixture');
      restoredQueue.setAccountScope('route-b');
      const client = new FirstMessageTimelineClient(), resumed = new NewSessionCreationStore();
      let online = false;
      restoredQueue.attach(client);
      resumed.attach(client, new TaskStore(), restoredQueue, new MessageStore(), async (): Promise<void> => {},
        (device: string): boolean => online && device === 'host');
      resumed.restoreDurableCreations((_params: NewSessionCreationParams): void => {});
      expect(resumed.getTask('timeline')).assertNull();
      restoredQueue.setAccountScope('route-a');
      resumed.restoreDurableCreations((_params: NewSessionCreationParams): void => {});
      expect(resumed.getRecoveryPresentation('timeline').status).assertEqual('waiting-connection');
      expect(client.creates).assertEqual(0); expect(client.enqueues).assertEqual(0);
      online = true; resumed.onCreationTargetReady('host');
      await timelineFlush();
      expect(client.creates).assertEqual(0); expect(client.enqueues).assertEqual(1);
      client.enqueueReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline","pendingQueue":[]}}'));
      await timelineFlush();
      expect(client.enqueues).assertEqual(2);
      client.enqueueReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline","pendingQueue":[]}}'));
      await timelineFlush();
      expect(restoredQueue.creationRecords().length).assertEqual(0);
      resumed.clearAll(false); store.clearAll(false);
      initialClient.createReply?.(initialClient.reply('{"ok":true,"result":{"sessionId":"timeline"}}'));
      await timelineFlush();
    });

    it('rebuilds_local_attachment_ownership_without_uploading_before_the_target_is_ready', 0, () => {
      const files = new CreationOutboxFixture(), writer = new InputQueueStore(files, '/fixture');
      writer.setAccountScope('route');
      const session = new RemoteSession(); session.id = 'timeline';
      const intent = new NewSessionCreationIntent();
      intent.session = session; intent.createOptions['id'] = session.id;
      const image = new RemoteImageRef();
      image.url = 'file://fixture/pending-creation-files/local/0'; image.originalName = 'draft.png';
      const doc = new SerializedComposerDocument(); doc.text = 'preserve';
      writer.reserveDocument('host', session, doc, [image], [], 'first', JSON.stringify(intent));
      const client = new FirstMessageTimelineClient(), store = new NewSessionCreationStore();
      const reader = new InputQueueStore(files, '/fixture'); reader.setAccountScope('route');
      store.attach(client, new TaskStore(), reader, new MessageStore(), async (): Promise<void> => {},
        (_device: string): boolean => false);
      store.restoreDurableCreations((params: NewSessionCreationParams): void => {
        const attachments = params.attachments;
        const staged = attachments === null ? undefined : attachments.images[0];
        expect(staged?.uri).assertEqual(image.url);
        expect(staged?.ref).assertNull();
        expect(staged?.status).assertEqual('failed');
      });
      expect(store.getRecoveryPresentation('timeline').status).assertEqual('waiting-connection');
      expect(client.creates).assertEqual(0); expect(client.enqueues).assertEqual(0);
    });

    it('adopts_a_recovered_worktree_task_without_recreating_it_or_resending_an_accepted_first_input',
      0, async (): Promise<void> => {
      const files = new CreationOutboxFixture(), outbox = new InputQueueStore(files, '/fixture');
      outbox.setAccountScope('route');
      const session = new RemoteSession(); session.id = 'timeline'; session.workingDir = '/project';
      const intent = new NewSessionCreationIntent();
      intent.session = session; intent.createOptions['id'] = session.id;
      intent.createAttempted = true; intent.worktreePath = '/managed/timeline';
      intent.worktree = {
        sessionId: session.id, baseRepo: '/project', sourceBranch: 'main',
        recoveryKey: 'recovery-key', name: 'managed-timeline',
      };
      const first = new SerializedComposerDocument(); first.text = 'first';
      outbox.reserveDocument('host', session, first, [], [], 'first', JSON.stringify(intent));
      outbox.acceptCreationFirst('host', session.id, 'first');
      const reader = new InputQueueStore(files, '/fixture'); reader.setAccountScope('route');
      const client = new FirstMessageTimelineClient(), store = new NewSessionCreationStore();
      reader.attach(client); store.attach(client, new TaskStore(), reader, new MessageStore(), async (): Promise<void> => {});
      let prepared = 0, claimed = 0;
      store.restoreDurableCreations((params: NewSessionCreationParams): void => {
        expect(params.intent?.worktree?.recoveryKey).assertEqual('recovery-key');
        params.prepareWorktree = async (): Promise<string> => { prepared++; return '/managed/timeline'; };
        params.finishWorktree = async (owned: boolean): Promise<void> => { if (owned) claimed++; };
      });
      await timelineFlush();
      expect(prepared).assertEqual(0); expect(claimed).assertEqual(1);
      expect(client.creates).assertEqual(0); expect(client.enqueues).assertEqual(0);
      expect(reader.creationRecords().length).assertEqual(0);
    });

    it('waiting_creation_wakes_for_its_target_without_creating_twice', 0, async () => {
      const client = new FirstMessageTimelineClient(), queue = new InputQueueStore();
      const store = new NewSessionCreationStore();
      let ready = false;
      store.attach(client, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {},
        (device: string): boolean => ready && device === 'host');
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline';
      params.firstMessageClientId = 'first'; params.firstMessageText = 'fixture';
      store.start(params);
      await timelineFlush();
      expect(store.getRecoveryPresentation('timeline').status).assertEqual('waiting-connection');
      expect(store.shouldBlockSessionSync('timeline')).assertTrue();
      expect(client.creates).assertEqual(0);
      ready = true;
      store.onCreationTargetReady('other-host');
      await timelineFlush();
      expect(client.creates).assertEqual(0);
      store.onCreationTargetReady('host');
      store.onCreationTargetReady('host');
      await timelineFlush();
      expect(client.creates).assertEqual(1);
      store.clearAll(false);
      client.createReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline"}}'));
      await timelineFlush();
      expect(client.enqueues).assertEqual(0);
    });

    it('finishes_creation_without_holding_a_topic_when_backgrounded_before_or_during_create', 0, async () => {
      for (const beforeSubscribe of [true, false]) {
        const client = new CreationTopicClient(), queue = new InputQueueStore();
        const store = new NewSessionCreationStore();
        queue.attach(client);
        store.attach(client, new TaskStore(), queue, new MessageStore(), async (): Promise<void> => {});
        const params = new NewSessionCreationParams();
        params.deviceId = 'host'; params.session.id = 'timeline';
        params.firstMessageClientId = 'first'; params.firstMessageText = 'fixture';
        store.start(params);
        if (!beforeSubscribe) await timelineFlush();
        store.setForeground(false);
        await timelineFlush();
        expect(client.creates).assertEqual(1);
        expect(client.topics.join(',')).assertEqual(beforeSubscribe ? '' : '+session:timeline,-session:timeline');
        let acknowledge = (): void => {};
        if (!beforeSubscribe) {
          client.subscribeReply = new Promise<Envelope>((resolve) => {
            acknowledge = (): void => resolve(client.reply('{"ok":true}'));
          });
          store.setForeground(true);
          expect(client.topics.join(',')).assertEqual('+session:timeline,-session:timeline,+session:timeline');
          store.setForeground(false);
        }
        client.createReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline"}}'));
        await timelineFlush();
        expect(client.enqueues).assertEqual(1);
        client.enqueueReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline","pendingQueue":[]}}'));
        await timelineFlush();
        expect(store.getTask('timeline')).assertNull();
        expect(client.topics.join(',')).assertEqual(beforeSubscribe ? '' :
          '+session:timeline,-session:timeline,+session:timeline,-session:timeline');
        acknowledge();
        await timelineFlush();
        store.setForeground(true);
        expect(client.topics.join(',')).assertEqual(beforeSubscribe ? '' :
          '+session:timeline,-session:timeline,+session:timeline,-session:timeline,-session:timeline');
        store.clearAll(false); queue.clearAll();
      }
    });

    it('reopening_observers_across_create_and_enqueue_receipts_keeps_one_intent', 0, async () => {
      const client = new FirstMessageTimelineClient(), queue = new InputQueueStore(), tasks = new TaskStore();
      const store = new NewSessionCreationStore();
      queue.attach(client);
      store.attach(client, tasks, queue, new MessageStore(), async (): Promise<void> => {});
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline';
      params.firstMessageClientId = 'first'; params.firstMessageText = 'fixture';
      let detach = store.onChanged((): void => {});
      store.start(params);
      await timelineFlush();
      expect(client.creates).assertEqual(1);
      expect(client.enqueues).assertEqual(0);
      expect(tasks.getSessions('host').length).assertEqual(1);
      expect(store.shouldBlockSessionSync('timeline')).assertTrue();
      detach();
      client.createReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline"}}'));
      await timelineFlush();
      detach = store.onChanged((): void => {});
      expect(client.enqueues).assertEqual(1);
      expect(queue.getBubbles('timeline', 'host').length).assertEqual(1);
      expect(store.getTask('timeline')?.status).assertEqual('running');
      detach();
      client.enqueueReply?.(client.reply('{"ok":true,"result":{"sessionId":"timeline","pendingQueue":[]}}'));
      await timelineFlush();
      detach = store.onChanged((): void => {});
      expect(store.getTask('timeline')).assertNull();
      expect(store.shouldBlockSessionSync('timeline')).assertFalse();
      expect(tasks.getSessions('host').length).assertEqual(1);
      expect(client.creates).assertEqual(1);
      expect(client.enqueues).assertEqual(1);
      detach(); store.clearAll(false); queue.clearAll();
    });

    // Unit, #13731: a single explicit host rejection before first input must
    // not be presented as an in-flight unknown result or dispatch the input.
    it('explicit_create_rejection_preserves_the_original_failed_task_for_recovery', 0, async () => {
      const client = new FirstMessageTimelineClient(), queue = new InputQueueStore(), tasks = new TaskStore();
      const store = new NewSessionCreationStore();
      queue.attach(client);
      store.attach(client, tasks, queue, new MessageStore(), async (): Promise<void> => {});
      const params = new NewSessionCreationParams();
      params.deviceId = 'host'; params.session.id = 'timeline';
      params.firstMessageClientId = 'first'; params.firstMessageText = 'fixture';
      store.start(params);
      await timelineFlush();
      client.createReply?.(client.reply('{"ok":false,"error":{"code":"PRECONDITION_FAILED","message":"fixture refusal"}}'));
      await timelineFlush();
      expect(store.getTask('timeline')?.status).assertEqual('create-failed');
      expect(store.getTask('timeline')?.error.includes('PRECONDITION_FAILED')).assertTrue();
      expect(tasks.getSessions('host').length).assertEqual(1);
      expect(client.creates).assertEqual(1);
      expect(client.enqueues).assertEqual(0);
      store.clearAll(false); queue.clearAll();
    });

    it('reopening_a_cleaned_host_picture_bypasses_the_computers_stale_upload_key', 0, async () => {
      let key = '', serial = 0; const removed: Set<string> = new Set();
      const port: OwnedHostMediaPort = { current: (): boolean => true,
        fetch: async (_device, _reference, _thumbnail, guard, skipCache): Promise<RemoteMediaFetchResult> => {
          guard(); if (!key || skipCache) key = 'temporary-' + (++serial);
          const result = new RemoteMediaFetchResult(); result.ossKey = key; return result;
        }, presign: async (value: string): Promise<string> => {
          if (removed.has(value)) throw new Error('MEDIA_GONE'); return 'https://media.example/' + value;
        }, remove: async (value: string): Promise<void> => { removed.add(value); }, decode: () => null };
      const first = new OwnedHostMedia(port);
      expect(await first.resolve('host', 'cindy-media://blobs/image.png', false)).assertEqual('https://media.example/temporary-1');
      first.dispose(); expect(removed.has('temporary-1')).assertTrue();
      const reopened = new OwnedHostMedia(port);
      expect(await reopened.resolve('host', 'cindy-media://blobs/image.png', false)).assertEqual('https://media.example/temporary-2');
      reopened.dispose();
    });
    // Unit tier: real cleanup entry, no owner network/storage. A key alone is not
    // permission to delete; only its still-current upload lease authorizes it.
    it('shared_cleanup_uses_the_original_upload_lease_and_revocation_cannot_fall_back', 0, async () => {
      const peer = sharedTaskHostPeerKey('share', 'host'), key = 'cindy/device-link/shared-task/share/device/object';
      const deleted: string[] = [];
      const off = registerScopedAttachments(peer, { current: (): boolean => true,
        upload: async (): Promise<string> => '', fetch: async (): Promise<Object | undefined> => undefined,
        delete: async (value: string): Promise<void> => { deleted.push(value); } });
      rememberScopedUpload(peer, key); await deleteUpload(key, 'must-not-be-used');
      expect(deleted.join(',')).assertEqual(key);
      rememberScopedUpload(peer, key); off(); let code = '';
      try { await deleteUpload(key, 'must-not-be-used'); } catch (error) { code = error instanceof Error ? error.message : ''; }
      expect(code).assertEqual('ACCESS_REVOKED'); expect(deleted.length).assertEqual(1);
    });
    // Unit tier: production status/pending entry points. One main-transport failure
    // must not erase an independent guest, and a revoked scope rejects late cards.
    it('main_disconnect_preserves_guest_metrics_and_guest_failure_is_exact', 0, () => {
      const messages = new MessageStore(), peer = sharedTaskHostPeerKey('share', 'host');
      const status = fixture('{"type":"status","data":{"isRunning":true,"outputTokens":40,"generationDurationMs":1000,"generationActive":true}}');
      messages.handleMakerEvent('owner-session', status, '', 'physical-host');
      messages.handleMakerEvent('guest-session', status, '', peer);
      expect(messages.getGenerationStatus('guest-session', peer).outputTokens).assertEqual(40);
      messages.invalidateOwnerLiveTailTrust();
      expect(messages.getGenerationStatus('owner-session', 'physical-host').outputTokens).assertEqual(0);
      expect(messages.getGenerationStatus('guest-session', peer).outputTokens).assertEqual(40);
      messages.invalidatePeerLiveTailTrust(peer);
      expect(messages.getGenerationStatus('guest-session', peer).outputTokens).assertEqual(0);
      messages.setCacheAccountScope('next-account');
    });
    it('scope_revocation_clears_only_its_draft_and_rejects_a_late_pending_snapshot', 0, async () => {
      const interactions = new InteractionStore(), client = new PendingSnapshotClient(); interactions.attach(client);
      const a = sharedTaskHostPeerKey('a', 'host'), b = sharedTaskHostPeerKey('b', 'host');
      const payload = fixture('{"sessionId":"session","request":{"requestId":"question","kind":"ask_user_question"}}');
      interactions.handleInteractionRequest(payload, a); interactions.handleInteractionRequest(payload, b);
      const draft = new AskUserDraft(); draft.customInput = 'keep B';
      interactions.saveAskDraft('question', draft, a, 'session'); interactions.saveAskDraft('question', draft, b, 'session');
      const pending = interactions.refreshPending(a, 'session'); expect(client.started).assertTrue();
      interactions.invalidateSession(a, 'session');
      const response = new Envelope(); response.payload = fixture('{"ok":true,"result":[{"requestId":"late","kind":"ask_user_question"}]}');
      client.release(response); await pending;
      expect(interactions.getPending('session', a).length).assertEqual(0);
      expect(interactions.readAskDraft('question', a, 'session')).assertNull();
      expect(interactions.getPending('session', b).length).assertEqual(1);
      expect(interactions.readAskDraft('question', b, 'session')?.customInput).assertEqual('keep B');
      interactions.clearAll();
    });
    // Unit tier: actual media lease with only RPC/presign service ports replaced.
    // Regression: old-account inline results and generated temporary objects must
    // not outlive the visible group, while original uploads must remain intact.
    it('owned_host_media_fences_account_change_and_cleans_only_temporary_objects', 0, async () => {
      let current = true; const removed: string[] = [];
      let release: (value: RemoteMediaFetchResult) => void = (_value: RemoteMediaFetchResult): void => {};
      let deferred = false;
      const port: OwnedHostMediaPort = { current: (): boolean => current,
        fetch: async (): Promise<RemoteMediaFetchResult> => {
          if (deferred) return new Promise<RemoteMediaFetchResult>((resolve) => { release = resolve; });
          const value = new RemoteMediaFetchResult(); value.ossKey = 'temporary'; return value;
        }, presign: async (): Promise<string> => 'https://media.example/image',
        remove: async (key: string): Promise<void> => { removed.push(key); }, decode: () => null };
      const resolver = new OwnedHostMedia(port);
      expect(await resolver.resolve('host', 'cindy-media://blobs/image.png', false)).assertEqual('https://media.example/image');
      resolver.dispose(); expect(removed.join(',')).assertEqual('temporary');
      const fresh = new OwnedHostMedia(port); deferred = true;
      const request = fresh.resolve('host', 'cindy-media://blobs/late.png', true); current = false; release(inlineMedia());
      let error = ''; try { await request; } catch (failure) { error = failure instanceof Error ? failure.message : ''; }
      expect(error).assertEqual('OWNER_CHANGED'); fresh.dispose();
      expect(removed.length).assertEqual(1);
    });
    it('canonical_guest_cannot_borrow_owned_host_media_even_when_a_port_accepts_it', 0, async () => {
      let calls = 0;
      const port: OwnedHostMediaPort = { current: (): boolean => true,
        fetch: async (): Promise<RemoteMediaFetchResult> => { calls++; return inlineMedia(); },
        presign: async (): Promise<string> => '', remove: async (): Promise<void> => {} };
      const resolver = new OwnedHostMedia(port); let error = '';
      try { await resolver.resolve(sharedTaskHostPeerKey('share', 'host'), 'cindy-media://blobs/image.png', true); }
      catch (failure) { error = failure instanceof Error ? failure.message : ''; }
      expect(error).assertEqual('OWNER_CHANGED'); expect(calls).assertEqual(0); resolver.dispose();
    });
    it('unregistered_shared_upload_fails_before_owner_storage_or_local_file_read', 0, async () => {
      const candidate = new ImageAttachmentCandidate(); candidate.uri = 'unreadable://photo';
      let message = '';
      try { await uploadImage(candidate, 'must-not-be-used', sharedTaskHostPeerKey('share', 'host')); }
      catch (error) { message = error instanceof Error ? error.message : ''; }
      expect(message).assertEqual('ACCESS_REVOKED');
    });

    it('invalid_shared_upload_reference_never_falls_back_to_owner_storage', 0, async () => {
      const peer = sharedTaskHostPeerKey('share', 'host'), calls: string[] = [];
      const sealed = 'invalid-authorized-service-reference';
      const off = registerScopedAttachments(peer, { current: (): boolean => true,
        upload: async (uri: string, name: string, mime: string): Promise<string> => { calls.push(JSON.stringify([uri, name, mime])); return sealed; },
        fetch: async (_ref: string): Promise<Object | undefined> => undefined });
      try {
        const candidate = new ImageAttachmentCandidate(); candidate.uri = 'private://photo';
        candidate.name = 'photo.png'; candidate.mimeType = 'image/png';
        let imageError = '', fileError = '';
        try { await uploadImage(candidate, 'unused', peer); } catch (error) { imageError = error instanceof Error ? error.message : ''; }
        try { await uploadDocument('private://file', 'report.txt', 'unused', peer); } catch (error) { fileError = error instanceof Error ? error.message : ''; }
        expect(imageError).assertEqual('SHARED_TASK_MEDIA_INVALID'); expect(fileError).assertEqual('SHARED_TASK_MEDIA_INVALID');
        expect(calls.length).assertEqual(2);
        expect(calls[0]).assertEqual(JSON.stringify(['private://photo', 'photo.png', 'image/png']));
      } finally { off(); }
    });

    it('revocation_discards_late_shared_upload_and_never_falls_back_to_owner', 0, async () => {
      const peer = sharedTaskHostPeerKey('share', 'host'); let current = true;
      let release: (value: string) => void = (_value: string): void => {};
      const waiting = new Promise<string>((resolve) => { release = resolve; });
      const off = registerScopedAttachments(peer, { current: (): boolean => current,
        upload: async (): Promise<string> => waiting, fetch: async (): Promise<Object | undefined> => undefined });
      const candidate = new ImageAttachmentCandidate(); candidate.uri = 'private://photo';
      const pending = uploadImage(candidate, 'unused', peer); current = false; release('late');
      let message = ''; try { await pending; } catch (error) { message = error instanceof Error ? error.message : ''; } finally { off(); }
      expect(message).assertEqual('ACCESS_REVOKED');
    });

    it('owner_device_snapshot_cannot_revoke_an_independent_shared_input', 0, () => {
      const queue = new InputQueueStore(), session = new RemoteSession(), document = new SerializedComposerDocument();
      session.id = 'session'; session.agentKind = 'codex'; document.text = 'one intent';
      const peer = sharedTaskHostPeerKey('share', 'host');
      queue.deferDocument(peer, session, document, [], [], 'same-client');
      queue.reconcileDeviceSnapshot(new Set<string>(), new Set<string>());
      expect(queue.isLocallyOwnedInput(peer, session.id, 'same-client')).assertTrue();
      expect(queue.getBubbles(session.id, peer).length).assertEqual(1);
      queue.clearAll();
    });
    it('replacing_the_owner_route_discards_only_owner_deferred_inputs_before_reuse', 0, () => {
      const queue = new InputQueueStore(), owner = new RemoteSession(), guest = new RemoteSession(), document = new SerializedComposerDocument();
      owner.id = 'owner'; owner.agentKind = 'codex'; guest.id = 'guest'; guest.agentKind = 'codex'; document.text = 'one intent';
      const peer = sharedTaskHostPeerKey('share', 'host');
      queue.deferDocument('host', owner, document, [], [], 'owner-input');
      queue.deferDocument(peer, guest, document, [], [], 'guest-input');
      queue.invalidateOwnerDevices();
      expect(queue.getBubbles(owner.id, 'host').length).assertEqual(0);
      expect(queue.getBubbles(guest.id, peer).length).assertEqual(1);
      expect(queue.isLocallyOwnedInput(peer, guest.id, 'guest-input')).assertTrue(); queue.clearAll();
    });
  });
}
