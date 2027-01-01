import { InputOutboxFilePort, PersistentInputOutbox } from '../main/ets/core/messages/PersistentInputOutbox';
import { describe, expect, it } from '@ohos/hypium';
import { DlClient, DlClientOptions, DlError, DlInvokeOptions } from '../main/ets/core/device-link/DlClient';
import { Envelope } from '../main/ets/core/device-link/DlProtocol';
import { RemoteImageRef, RemoteSerializedAttachment } from '../main/ets/core/attachments/AttachmentModels';
import { SerializedComposerDocument } from '../main/ets/core/messages/ComposerDocument';
import { TeammateRoster } from '../main/ets/core/tasks/TeammateRoster';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';
import {
  allHeldCount, QueueEditLease, InputQueueStore, parseInputProjection, parseQueuedInputItem, pendingQueueBubbleRenderKey, queuedInputDisplayText,
} from '../main/ets/core/messages/InputQueueStore';
import {
  readUsageLimitWait, shouldShowUsageLimitWait, usageLimitWaitCancelUnsupported,
} from '../main/ets/core/messages/UsageLimitWait';

/** 投影里的一条排队消息；extra 覆盖默认字段。 */
function queuedRow(extra: string): Record<string, Object> {
  const base = JSON.parse('{"clientId":"q","text":"agent-only","persistedContent":"shown","model":"m","workingDir":"/w",'
    + '"createOpts":{},"chatMessage":{"role":"user","createdAt":"2026-11-09T00:00:00Z"}}') as Record<string, Object>;
  const patch = JSON.parse(extra) as Record<string, Object>;
  Object.keys(patch).forEach((key: string) => { base[key] = patch[key]; });
  return base;
}

class QueueDeferredValue<T> {
  promise: Promise<T>;
  resolve: (value: T) => void = (_value: T): void => {};

  constructor() {
    this.promise = new Promise<T>((resolve) => { this.resolve = resolve; });
  }
}

class QueueInvokeCall {
  deviceId: string = '';
  channel: string = '';
  args: Object[] = [];
}

function queueProjection(sessionId: string, resumeAt: number = 0, error: string = 'usage limited'): Object {
  const raw: Record<string, Object> = {};
  raw['sessionId'] = sessionId;
  raw['pendingQueue'] = [];
  raw['error'] = error;
  raw['errorRetryText'] = 'retry original message';
  if (resumeAt !== 0) {
    const wait: Record<string, Object> = {};
    wait['resumeAt'] = resumeAt;
    raw['usageLimitWait'] = wait;
  }
  return raw;
}

function queueResponse(result: Object | undefined): Envelope {
  const payload: Record<string, Object> = {};
  payload['ok'] = true;
  if (result !== undefined) payload['result'] = result;
  const envelope = new Envelope();
  envelope.payload = payload;
  return envelope;
}

function queueFailure(code: string, message: string): Envelope {
  const failure: Record<string, Object> = {};
  failure['code'] = code;
  failure['message'] = message;
  const payload: Record<string, Object> = {};
  payload['ok'] = false;
  payload['error'] = failure;
  const envelope = new Envelope();
  envelope.payload = payload;
  return envelope;
}

class TopicQueueClient extends DlClient {
  root: string = 'first';
  constructor() { super(new DlClientOptions()); }
  async invoke(_device: string, options: DlInvokeOptions): Promise<Envelope> {
    options.preSend?.();
    if (options.channel === 'maker:remote-resources:get') {
      const resource: Record<string, Object> = { 'ref': (options.args[0] as Record<string, Object>)['ref'] };
      return queueResponse(resource);
    }
    if (options.channel === 'local-db:bots:get') {
      const root: Record<string, Object> = { 'rootSessionId': 'old', 'rootClientId': this.root };
      const thread: Record<string, Object> = { 'id': 'topic', 'role': 'thread', 'status': 'active', 'threadRoot': root };
      const profile: Record<string, Object> = { 'dmThreadsSupported': true, 'canonicalSessionId': 'new', 'sessions': [thread] };
      return queueResponse(profile);
    }
    if (options.channel === 'local-db:sessions:get-many') {
      const session: Record<string, Object> = { 'id': 'topic', 'source': 'bot', 'status': 'active', 'title': 'pinned', 'pinnedAt': '2026-12-01T00:00:00Z' };
      return queueResponse([session]);
    }
    if (options.channel === 'local-db:sessions:get') {
      const session: Record<string, Object> = { 'id': 'topic', 'source': 'bot', 'status': 'active' };
      return queueResponse(session);
    }
    throw new Error('UNEXPECTED_TOPIC_CHANNEL');
  }
}

class UsageWaitQueueClient extends DlClient {
  calls: QueueInvokeCall[] = [];
  epochs: Map<string, number> = new Map();
  cancelResponse: Envelope = queueResponse(true);
  projectionResponse: Envelope = queueResponse(queueProjection('session'));
  cancelFailure: DlError | undefined = undefined;
  enqueueFailure: Error | undefined = undefined;
  removeFailure: DlError | undefined = undefined;
  delayedRemove: QueueDeferredValue<Envelope> | undefined = undefined;
  online: boolean = false;
  delayedCancel: QueueDeferredValue<Envelope> | undefined = undefined;
  delayedProjection: QueueDeferredValue<Envelope> | undefined = undefined;
  projectionRequested: QueueDeferredValue<boolean> = new QueueDeferredValue<boolean>();

  constructor() {
    super(new DlClientOptions());
  }

  connectionIdentity(deviceId: string): string {
    return String(this.epochs.get(deviceId) ?? 1);
  }

  getStatus(): string {
    return this.online ? 'online' : super.getStatus();
  }

  invoke(deviceId: string, options: DlInvokeOptions): Promise<Envelope> {
    if (options.preSend !== undefined) options.preSend();
    const call = new QueueInvokeCall();
    call.deviceId = deviceId;
    call.channel = options.channel;
    call.args = options.args;
    this.calls.push(call);
    if (options.channel === 'maker:input:set-edit-lock') {
      const result: Record<string, Object> = { 'sessionId': options.args[0],
        'editLockId': (options.args[3] as Record<string, Object>)['editLockId'] };
      return Promise.resolve(queueResponse(result));
    }
    if (options.channel === 'maker:input:cancel-usage-limit-wait') {
      if (this.cancelFailure !== undefined) return Promise.reject(this.cancelFailure);
      return this.delayedCancel?.promise ?? Promise.resolve(this.cancelResponse);
    }
    if (options.channel === 'maker:input:enqueue') {
      return this.enqueueFailure !== undefined ? Promise.reject(this.enqueueFailure)
        : Promise.resolve(queueResponse(queueProjection('session', 0, '')));
    }
    if (options.channel === 'maker:input:update-content') {
      const result: Record<string, Object> = {};
      result['sessionId'] = 'session';
      result['pendingQueue'] = [options.args[2]];
      return Promise.resolve(queueResponse(result));
    }
    if (options.channel === 'maker:input:remove') {
      if (this.removeFailure !== undefined) return Promise.reject(this.removeFailure);
      return this.delayedRemove?.promise ?? Promise.resolve(this.projectionResponse);
    }
    if (options.channel === 'maker:input:set-hold' || options.channel === 'maker:input:resume'
      || options.channel === 'maker:input:stop'
      || options.channel === 'maker:input:clear-error'
      || options.channel === 'maker:input:retry-last-error') return Promise.resolve(this.projectionResponse);
    if (options.channel === 'maker:input:get-projection') {
      this.projectionRequested.resolve(true);
      return this.delayedProjection?.promise ?? Promise.resolve(this.projectionResponse);
    }
    return Promise.reject(new Error('UNEXPECTED_QUEUE_CHANNEL'));
  }
}

function waitingQueue(client: UsageWaitQueueClient): InputQueueStore {
  const store = new InputQueueStore();
  store.attach(client);
  store.handleProjectionPush(queueProjection('session', 1000), 'device');
  return store;
}

async function cancellationError(store: InputQueueStore): Promise<string> {
  try {
    await store.cancelUsageLimitWait('device', 'session');
    return '';
  } catch (error) {
    return error instanceof Error ? error.message : String(error);
  }
}

class MemoryOutboxFiles implements InputOutboxFilePort {
  rows: Map<string, string> = new Map();
  mkdir(_path: string): void {}
  list(path: string): string[] {
    const prefix = path + '/';
    return Array.from(this.rows.keys()).filter((key: string): boolean => key.startsWith(prefix))
      .map((key: string): string => key.slice(prefix.length));
  }
  readText(path: string): string | undefined { return this.rows.get(path); }
  writeAtomic(_temp: string, path: string, raw: string): void { this.rows.set(path, raw); }
  unlinks: string[] = [];
  unlink(path: string): void { this.unlinks.push(path); this.rows.delete(path); }
}

function retainedProjection(generation: string, sessionId: string = 'session'): Object {
  const raw = queueProjection(sessionId, 0, '') as Record<string, Object>;
  const retained: Record<string, Object> = {};
  retained['item'] = queuedRow('{"clientId":"held"}');
  retained['generation'] = generation;
  raw['unsentInputs'] = [retained];
  return raw;
}

export default function v132QueueTests(): void {
  describe('queuedMessageEdit', () => {
    it('execution_pause_keeps_rows_paused_and_only_resumes_without_a_blocking_lock', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      const projection = queueProjection('session', 0, '') as Record<string, Object>;
      projection['pendingQueue'] = [queuedRow('{"clientId":"first"}')];
      projection['queueInteractionLocks'] = ['execution-pause', 'session-rewind'];
      store.handleProjectionPush(projection, 'device');
      expect(store.getBubbles('session', 'device')[0].phase).assertEqual('paused');
      await store.resume('device', 'session');
      expect(client.calls.length).assertEqual(0);
      projection['queueInteractionLocks'] = ['execution-pause'];
      store.handleProjectionPush(projection, 'device');
      await store.resume('device', 'session');
      expect(client.calls[0].channel).assertEqual('maker:input:resume');
      expect(JSON.stringify(client.calls[0].args)).assertEqual('["session",{"resumeExecution":true}]');
    });

    it('reopens_deferred_rows_in_submission_order_even_when_wall_clock_moves_back', 0, () => {
      const files = new MemoryOutboxFiles();
      const writer = new PersistentInputOutbox(files);
      writer.initFilesDir('/fixture');
      writer.setAccountScope('account');
      const first = queuedRow('{"clientId":"one"}'), last = queuedRow('{"clientId":"two"}');
      first['chatMessage'] = JSON.parse('{"createdAt":"2026-01-02"}') as Record<string, Object>;
      last['chatMessage'] = JSON.parse('{"createdAt":"2026-01-01"}') as Record<string, Object>;
      writer.put('device', 'session', first, false, true);
      writer.put('device', 'session', last, false, true);
      writer.put('device', 'session', first, true);
      const reader = new PersistentInputOutbox(files);
      reader.initFilesDir('/fixture');
      reader.setAccountScope('account');
      expect(reader.forSession('device', 'session').map(row => row.item['clientId']).join(',')).assertEqual('one,two');
    });

    it('delivered_history_only_deletes_records_that_exist_including_ones_that_could_not_be_loaded', 0, () => {
      const files = new MemoryOutboxFiles(), writer = new PersistentInputOutbox(files);
      writer.initFilesDir('/fixture'); writer.setAccountScope('account');
      for (const id of ['kept', 'broken']) writer.put('device', 'session', queuedRow(`{"clientId":"${id}"}`), false, true);
      const broken = Array.from(files.rows.keys())[1]; files.rows.set(broken, '{');
      const outbox = new PersistentInputOutbox(files);
      outbox.initFilesDir('/fixture'); outbox.setAccountScope('account');
      for (let round = 0; round < 3; round++) {
        for (let i = 0; i < 80; i++) outbox.remove('device', 'session', `delivered-${i}`);
        outbox.remove('device', 'session', 'broken');
      }
      expect(files.unlinks.join()).assertEqual(broken); expect(files.rows.size).assertEqual(1);
      outbox.remove('device', 'session', 'kept');
      expect(files.unlinks.length).assertEqual(2); expect(files.rows.size).assertEqual(0);
    });

    it('confirms_deletion_using_the_latest_retained_generation', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((device: string): boolean => device === 'device');
      store.handleProjectionPush(retainedProjection('old'), 'device');
      const intent = store.describePendingDeletion('device', 'session', 'held');
      expect(intent?.effect).assertEqual('host');
      if (intent === null) return;
      store.handleProjectionPush(retainedProjection('new'), 'device');
      const result = await store.confirmPendingDeletion(intent, (): boolean => true);
      expect(result).assertEqual('submitted');
      expect(JSON.stringify(client.calls[0].args)).assertEqual('["session",null,{"unsentInput":{"action":"delete","clientId":"held","generation":"new"}}]');
    });

    it('only changes the selected hold on capable computers and counts a fully held queue', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      const raw = queueProjection('session', 0, '') as Record<string, Object>;
      const first = queuedRow('{"clientId":"one","held":true}');
      raw['pendingQueue'] = [first, queuedRow('{"clientId":"two"}')];
      store.handleProjectionPush(raw, 'device');
      await store.setHold('device', 'session', 'one', false);
      expect(client.calls.length).assertEqual(0);
      raw['queueHoldPerMessage'] = true;
      store.handleProjectionPush(raw, 'device');
      expect(store.getBubbles('session', 'device').map(row => row.hold).join(',')).assertEqual('held,available');
      expect(allHeldCount(store.getProjection('session', 'device'))).assertEqual(0);
      raw['pendingQueue'] = [first, queuedRow('{"clientId":"two","held":true}')];
      client.projectionResponse = queueResponse(raw);
      await store.setHold('device', 'session', 'two', true);
      expect(JSON.stringify(client.calls[0].args)).assertEqual('["session","two"]');
      expect(allHeldCount(store.getProjection('session', 'device'))).assertEqual(2);
      await store.setHold('device', 'session', 'one', false);
      expect(JSON.stringify(client.calls[1].args)).assertEqual('["session",null,{"releaseClientId":"one"}]');
    });

    // #9064 / unit: only the host-marked boundary and its successors wait, even though queuePaused is false.
    it('shows_the_host_stop_point_in_order_and_clears_it_on_a_legacy_projection', 0, () => {
      const store = new InputQueueStore();
      const projection = queueProjection('session', 0, '') as Record<string, Object>;
      const first = queuedRow('{"clientId":"first"}');
      const second = queuedRow('{"clientId":"second","held":true}');
      const third = queuedRow('{"clientId":"third"}');
      projection['pendingQueue'] = [first, second, third];
      store.handleProjectionPush(projection, 'device');
      const held = store.getBubbles('session', 'device');
      expect(held.map(row => row.hold).join(',')).assertEqual(',stop,behind');
      expect(held.map(row => row.phase).join(',')).assertEqual('queued,queued,queued');
      projection['pendingQueue'] = [first, queuedRow('{"clientId":"second"}'), third];
      store.handleProjectionPush(projection, 'device');
      const legacy = store.getBubbles('session', 'device');
      expect(legacy.map(row => row.hold).join(',')).assertEqual(',,');
      expect(pendingQueueBubbleRenderKey(held[1]) === pendingQueueBubbleRenderKey(legacy[1])).assertFalse();
      store.clearAll();
    });

    // Unit #14119: a newer push must beat an older operation reply, and an
    // in-flight unknown write must be reconciled by reading, not replaying.
    it('deduplicates_retained_push_and_fences_older_mutation_reply', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((device: string): boolean => device === 'device');
      const old = retainedProjection('old');
      store.handleProjectionPush(old, 'device');
      store.handleProjectionPush(old, 'device');
      expect(store.getBubbles('session', 'device').length).assertEqual(1);
      const held = new QueueDeferredValue<Envelope>();
      client.delayedRemove = held;
      const retry = store.mutateUnsent('device', 'session', 'held', 'old', 'retry');
      store.handleProjectionPush(retainedProjection('new'), 'device');
      held.resolve(queueResponse(queueProjection('session', 0, '')));
      await retry;
      expect(store.getBubbles('session', 'device')[0].unsentGeneration).assertEqual('new');
      store.clearAll();
    });

    // Unit #14119: the host claims a previously queued ID without history evidence.
    it('retained_head_never_becomes_accepted_or_settling', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((device: string): boolean => device === 'device');
      const pending = queueProjection('session', 0, '') as Record<string, Object>;
      pending['pendingQueue'] = [queuedRow('{"clientId":"held"}')];
      store.handleProjectionPush(pending, 'device');
      const update = retainedProjection('g1') as Record<string, Object>;
      update['pendingQueue'] = [queuedRow('{"clientId":"second"}')];
      store.handleProjectionPush(update, 'device');
      const bubbles = store.getBubbles('session', 'device');
      expect(bubbles.map(row => row.clientId + ':' + row.phase).join(',')).assertEqual('held:unsent,second:queued');
      expect(bubbles.some(row => row.phase === 'settling')).assertFalse();
      expect(store.getInputDeliveryState('session', 'held', 'device') === 'accepted').assertFalse();
      await store.remove('device', 'session', 'held');
      expect(client.calls.length).assertEqual(0);
      store.setDeliveredClientIds('session', new Set<string>(['held']), 'device');
      expect(store.getBubbles('session', 'device').map(row => row.clientId).join()).assertEqual('second');
      store.clearAll();
    });

    it('companion topics preserve their old root across a new main session and reject rebinding on replay', 0, async () => {
      const client = new TopicQueueClient();
      const roster = new TeammateRoster(client, async (): Promise<void> => {});
      const topics = await roster.topicIndex('device', 'bot', 'new');
      expect(topics?.length).assertEqual(1);
      expect(topics?.[0].title).assertEqual('pinned');
      expect(topics?.[0].pinnedAt).assertEqual('2026-12-01T00:00:00Z');
      await roster.verifyTopic('device', topics![0]);
      roster.enterTopic('device', topics![0]);
      expect(roster.topic('other', 'topic') === undefined).assertTrue();
      const files = new MemoryOutboxFiles(), first = new PersistentInputOutbox(files);
      first.topicFor = (device, session) => roster.topic(device, session);
      first.initFilesDir('/fixture'); first.setAccountScope('account');
      first.put('device', 'topic', { 'clientId': 'id', 'text': 'draft', 'persistedContent': 'draft' }, false);
      roster.leaveTopic('device', 'topic');
      expect(first.topicBinding('device', 'topic', 'new-id') === undefined).assertTrue();
      await roster.verifyTopic('device', topics![0]);
      expect(roster.topic('device', 'topic') === undefined).assertTrue();
      const next = new PersistentInputOutbox(files);
      next.initFilesDir('/fixture'); next.setAccountScope('account');
      const topic = next.forSession('device', 'topic')[0].topic!;
      expect(topic.rootSessionId).assertEqual('old');
      client.root = 'another';
      let failure = '';
      try { await roster.verifyTopic('device', topic); }
      catch (error) { failure = (error as DlError).code; }
      expect(failure).assertEqual('PRECONDITION_FAILED');
      expect(roster.topic('device', 'topic') === undefined).assertTrue();
    });

    it('transient topic validation stays unsent until reconnect without reconciling an enqueue', 0, async () => {
      for (const code of ['INVOKE_TIMEOUT', 'DEVICE_LINK_BUSY', 'NOT_CONNECTED']) {
        const files = new MemoryOutboxFiles(), store = new InputQueueStore(files, '/fixture');
        const client = new UsageWaitQueueClient();
        client.online = true;
        store.attach(client);
        store.setAccountScope('owner');
        let attempts = 0;
        store.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
          async (): Promise<void> => { if (++attempts === 1) throw new DlError(code, code, true); });
        const task = new RemoteSession();
        task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
        await store.enqueueText('device', task, 'draft', [], 'topic-id');
        expect(client.calls.length).assertEqual(0);
        expect(store.getBubbles('session', 'device')[0].phase).assertEqual('connection-waiting');
        expect(Array.from(files.rows.values())[0].includes('"sendStarted":false')).assertTrue();
        await store.resyncDevice('device');
        expect(attempts).assertEqual(2);
        expect(client.calls.filter(call => call.channel === 'maker:input:enqueue').length).assertEqual(1);
        store.clearAll();
      }
    });

    it('retries an online topic timeout in order and cancels pending retries on clearAll', 0, async () => {
      const task = new RemoteSession();
      task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
      const client = new UsageWaitQueueClient(), clearedClient = new UsageWaitQueueClient();
      client.online = true;
      clearedClient.online = true;
      const store = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
      const cleared = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
      let attempts = 0, clearedAttempts = 0;
      store.attach(client);
      cleared.attach(clearedClient);
      store.setAccountScope('owner');
      cleared.setAccountScope('owner');
      store.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
        async (): Promise<void> => { if (++attempts === 1) throw new DlError('INVOKE_TIMEOUT', 'timeout', true); });
      cleared.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
        async (): Promise<void> => { if (++clearedAttempts === 1) throw new DlError('DEVICE_LINK_BUSY', 'busy', true); });
      try {
        await cleared.enqueueText('device', task, 'cancel', [], 'cancelled');
        cleared.clearAll();
        await store.enqueueText('device', task, 'one', [], 'first');
        await store.enqueueText('device', task, 'two', [], 'second');
        expect(client.calls.length).assertEqual(0);
        expect(attempts).assertEqual(1);
        await new Promise<void>((resolve) => { setTimeout(resolve, 2100); });
        expect(attempts).assertEqual(3);
        expect(client.calls.length).assertEqual(2);
        expect(client.calls[0].channel).assertEqual('maker:input:enqueue');
        expect(client.calls[1].channel).assertEqual('maker:input:enqueue');
        expect((client.calls[0].args[1] as Record<string, Object>)['clientId']).assertEqual('first');
        expect((client.calls[1].args[1] as Record<string, Object>)['clientId']).assertEqual('second');
        expect(clearedAttempts).assertEqual(1);
        expect(clearedClient.calls.length).assertEqual(0);
      } finally { store.clearAll(); }
    });

    it('keeps delivering waiting topic messages after a removal or a stop', 0, async () => {
      const task = new RemoteSession();
      task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
      const expected: Record<string, string> = { 'first': 'second', 'second': 'first', '': 'first,second' };
      for (const removed of ['first', 'second', '']) {
        const client = new UsageWaitQueueClient(), store = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
        client.online = true;
        store.attach(client);
        store.setAccountScope('owner');
        let attempts = 0;
        store.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
          async (): Promise<void> => { if (++attempts === 1) throw new DlError('INVOKE_TIMEOUT', 'timeout', true); });
        try {
          await store.enqueueText('device', task, 'one', [], 'first');
          await store.enqueueText('device', task, 'two', [], 'second');
          if (removed) await store.remove('device', 'session', removed);
          else await store.stop('device', 'session');
          await new Promise<void>((resolve) => { setTimeout(resolve, 2100); });
          const sent = client.calls.filter(call => call.channel === 'maker:input:enqueue')
            .map((call): string => String((call.args[1] as Record<string, Object>)['clientId']));
          expect(sent.join(',')).assertEqual(expected[removed]);
        } finally { store.clearAll(); }
      }
    });

    it('keeps delivering topic messages interrupted while their topic is being checked', 0, async () => {
      const task = new RemoteSession();
      task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
      const run = async (queued: boolean, action: string, expected: string): Promise<void> => {
        const client = new UsageWaitQueueClient(), store = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
        client.online = !queued;
        store.attach(client);
        store.setAccountScope('owner');
        const started = new QueueDeferredValue<boolean>(), gate = new QueueDeferredValue<boolean>();
        let attempts = 0;
        store.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
          async (): Promise<void> => { if (++attempts === 1) { started.resolve(true); await gate.promise; } });
        try {
          const first = store.enqueueText('device', task, 'one', [], 'first');
          if (queued) {
            await first;
            await store.enqueueText('device', task, 'two', [], 'second');
            client.online = true;
            void store.resyncDevice('device');
          }
          await started.promise;
          if (action === 'stop') await store.stop('device', 'session');
          else if (action === 'offline') store.pauseDevice('device');
          else await store.remove('device', 'session', action);
          gate.resolve(true);
          await first;
          await new Promise<void>((resolve) => { setTimeout(resolve, 10); });
          if (action === 'offline') await store.resyncDevice('device');
          else await new Promise<void>((resolve) => { setTimeout(resolve, 2100); });
          const sent = client.calls.filter(call => call.channel === 'maker:input:enqueue')
            .map((call): string => String((call.args[1] as Record<string, Object>)['clientId']));
          expect(action + ':' + sent.join(',')).assertEqual(action + ':' + expected);
        } finally { store.clearAll(); }
      };
      await Promise.all([run(true, 'first', 'second'), run(true, 'second', 'first'), run(true, 'stop', 'first,second'),
        run(false, 'stop', 'first'), run(false, 'offline', 'first'), run(false, 'first', '')]);
    });

    it('retries a busy topic from the saved outbox before the page is opened', 0, async () => {
      const files = new MemoryOutboxFiles(), outbox = new PersistentInputOutbox(files);
      outbox.initFilesDir('/fixture');
      outbox.setAccountScope('owner');
      outbox.topicFor = () => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' });
      outbox.put('device', 'session', queuedRow('{"clientId":"saved"}'), false);
      const store = new InputQueueStore(files, '/fixture'), client = new UsageWaitQueueClient();
      client.online = true;
      store.attach(client);
      store.setAccountScope('owner');
      let attempts = 0;
      store.setTopicBinding(() => undefined, async (): Promise<void> => {
        if (++attempts === 1) throw new DlError('DEVICE_LINK_BUSY', 'busy', true);
      });
      try {
        await store.retry('device', 'session', 'saved');
        expect(attempts).assertEqual(1);
        expect(client.calls.length).assertEqual(0);
        await new Promise<void>((resolve) => { setTimeout(resolve, 2100); });
        expect(attempts).assertEqual(2);
        expect(client.calls.length).assertEqual(1);
        expect(client.calls[0].channel).assertEqual('maker:input:enqueue');
      } finally { store.clearAll(); }
    });

    it('changed topic binding fails before enqueue without reconciliation or automatic resend', 0, async () => {
      const files = new MemoryOutboxFiles(), store = new InputQueueStore(files, '/fixture');
      const client = new UsageWaitQueueClient();
      client.online = true;
      store.attach(client);
      store.setAccountScope('owner');
      let attempts = 0;
      store.setTopicBinding(() => ({ botId: 'bot', sessionId: 'session', rootSessionId: 'old', rootClientId: 'root' }),
        async (): Promise<void> => { attempts++; throw new DlError('PRECONDITION_FAILED', 'binding changed'); });
      const task = new RemoteSession();
      task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
      let failure = '';
      try { await store.enqueueText('device', task, 'draft', [], 'topic-id'); }
      catch (error) { failure = (error as Error).message; }
      expect(failure).assertEqual('binding changed');
      expect(store.getBubbles('session', 'device')[0].phase).assertEqual('failed');
      expect(Array.from(files.rows.values())[0].includes('"sendStarted":false')).assertTrue();
      await store.resyncDevice('device');
      expect(attempts).assertEqual(1);
      expect(client.calls.length).assertEqual(0);
      store.clearAll();
    });

    it('resync unlocks an acknowledged edit lease once after leaving the page offline', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      store.activateSession('device', 'session');
      const lease = new QueueEditLease('editing');
      await store.setEditLock('device', 'session', 'row', true, lease);
      store.pauseDevice('device');
      store.deactivateSession('device', 'session');
      await store.setEditLock('device', 'session', 'row', false, lease);
      expect(client.calls.length).assertEqual(1);
      await store.resyncDevice('device');
      await store.resyncDevice('device');
      expect(client.calls.length).assertEqual(2);
      expect(client.calls[1].args[2]).assertFalse();
      expect((client.calls[1].args[3] as Record<string, Object>)['editLockId']).assertEqual('editing');
      store.clearAll();
    });

    it('reconnect delivers an unsent item after leaving the page but never after revocation', 0, async () => {
      for (const revoked of [false, true]) {
        const client = new UsageWaitQueueClient(), store = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
        store.attach(client);
        store.setAccountScope('owner');
        store.activateSession('device', 'session');
        const task = new RemoteSession();
        task.id = 'session'; task.model = 'm'; task.workingDir = '/w';
        await store.enqueueText('device', task, 'waiting', [], 'waiting-id');
        store.deactivateSession('device', 'session');
        if (revoked) store.invalidateDevice('device');
        else store.pauseDevice('device');
        client.online = true;
        await store.resyncDevice('device');
        await store.resyncDevice('device');
        expect(client.calls.filter(call => call.channel === 'maker:input:enqueue').length).assertEqual(revoked ? 0 : 1);
        store.clearAll();
      }
    });

    it('limits cloud home guidance to the original pending outbox until removal', 0, async () => {
      const store = new InputQueueStore(new MemoryOutboxFiles(), '/fixture');
      store.setAccountScope('owner');
      store.attach(new UsageWaitQueueClient());
      const task = new RemoteSession();
      task.id = 'session';
      task.workingDir = '/w';
      task.model = 'm';
      await store.enqueueText('device', task, 'waiting', [], 'queued-home');
      expect(store.waitingForCloudHome('device', 'session')).assertTrue();
      expect(store.waitingForCloudHome('other', 'session')).assertFalse();
      expect(store.waitingForCloudHome('device', 'other')).assertFalse();
      await store.remove('device', 'session', 'queued-home');
      expect(store.waitingForCloudHome('device', 'session')).assertFalse();
      store.clearAll();
    });

    // Unit #14119: a sent marker survives a new store and only the host may claim/retry it.
    it('restarts after lost enqueue receipt and clears disk on an exact retained input', 0, async () => {
      const files = new MemoryOutboxFiles();
      const initial = new UsageWaitQueueClient();
      initial.online = true;
      initial.enqueueFailure = new DlError('INVOKE_TIMEOUT', 'lost receipt', true) as Error;
      initial.projectionResponse = queueFailure('INVOKE_TIMEOUT', 'not yet reachable');
      const writer = new InputQueueStore(files, '/fixture');
      writer.setAccountScope('owner');
      writer.attach(initial);
      const task = new RemoteSession(); task.id = 'session'; task.workingDir = '/w'; task.model = 'm';
      try { await writer.enqueueText('device', task, 'shown', [], 'held'); } catch (_) {}
      expect(initial.calls.filter(call => call.channel === 'maker:input:enqueue').length).assertEqual(1);
      expect(writer.hasPersistedDocument('device', 'session', 'held')).assertTrue();
      expect(Array.from(files.rows.values())[0].includes('"sendStarted":true')).assertTrue();
      const reader = new InputQueueStore(files, '/fixture');
      const client = new UsageWaitQueueClient();
      client.online = true;
      reader.attach(client);
      reader.setAccountScope('owner');
      reader.setUnsentScope((_device: string): boolean => true);
      expect(reader.getBubbles('session', 'device').map(row => row.clientId + ':' + row.phase).join()).assertEqual('held:failed');
      reader.handleProjectionPush(retainedProjection('10'), 'device');
      expect(reader.getBubbles('session', 'device').map(row => row.clientId + ':' + row.phase).join()).assertEqual('held:unsent');
      expect(reader.hasPersistedDocument('device', 'session', 'held')).assertFalse();
      expect(files.rows.size).assertEqual(0);
      expect(reader.getInputDeliveryState('session', 'held', 'device') === 'accepted').assertFalse();
      await reader.retry('device', 'session', 'held');
      client.projectionResponse = queueResponse(retainedProjection('10'));
      await reader.resyncDevice('device');
      expect(client.calls.some(call => call.channel === 'maker:input:enqueue')).assertFalse();
      writer.clearAll();
      reader.clearAll();
    });

    it('silently skips an old generation before send and keeps identical input text scoped to each session', 0, async () => {
      const store = new InputQueueStore(), client = new UsageWaitQueueClient();
      store.attach(client);
      store.setUnsentScope((_device: string): boolean => true);
      const link = new QueueDeferredValue<boolean>();
      store.setLinkOpener(async (_device: string): Promise<void> => { await link.promise; });
      store.handleProjectionPush(retainedProjection('10'), 'device');
      store.handleProjectionPush(retainedProjection('10', 'other'), 'device');
      const stale = store.mutateUnsent('device', 'session', 'held', '10', 'retry');
      store.handleProjectionPush(retainedProjection('2'), 'device');
      link.resolve(true);
      await stale;
      expect(client.calls.length).assertEqual(0);
      expect(store.getBubbles('session', 'device')[0].unsentGeneration).assertEqual('2');
      expect(store.getBubbles('other', 'device')[0].unsentGeneration).assertEqual('10');
      store.setDeliveredClientIds('session', new Set<string>(['held']), 'device');
      expect(store.getBubbles('session', 'device').length).assertEqual(0);
      expect(store.getBubbles('other', 'device').length).assertEqual(1);
      store.clearAll();
    });

    it('does not read projection after a deterministic structured write refusal', 0, async () => {
      const store = new InputQueueStore(), client = new UsageWaitQueueClient();
      store.attach(client);
      store.setUnsentScope((_device: string): boolean => true);
      store.handleProjectionPush(retainedProjection('10'), 'device');
      client.removeFailure = new DlError('PRECONDITION_FAILED', 'already changed', true);
      let rejected = false;
      try { await store.mutateUnsent('device', 'session', 'held', '10', 'retry'); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
      expect(client.calls.map(call => call.channel).join()).assertEqual('maker:input:remove');
      store.clearAll();
    });

    it('guards retry and clear with the displayed failure and preserves legacy request shape', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      store.attach(client);
      const old = queueProjection('session') as Record<string, Object>;
      const newFailure = queueProjection('session') as Record<string, Object>;
      const first: Record<string, Object> = { 'id': 'first', 'action': 'retry', 'targetClientId': 'q' };
      const second: Record<string, Object> = { 'id': 'second', 'action': 'dismiss' };
      old['tailRecovery'] = first;
      old['recovery'] = JSON.parse('{"kind":"active-turn","item":{"clientId":" original "}}') as Object;
      newFailure['tailRecovery'] = second;
      newFailure['recovery'] = JSON.parse('{"kind":"queue-head","clientId":"next"}') as Object;
      store.handleProjectionPush(old, 'device');
      const displayed = store.getProjection('session', 'device');
      expect(displayed.tailRecoveryAction).assertEqual('retry');
      store.handleProjectionPush(newFailure, 'device');
      client.projectionResponse = queueResponse(newFailure);
      await store.retryLastError('device', 'session', displayed.tailRecoveryId, displayed.recoveryClientId);
      await store.clearError('device', 'session', displayed.tailRecoveryId);
      await store.clearError('device', 'session');
      expect(JSON.stringify(client.calls[0].args)).assertEqual('["session",{"expectedTailRecoveryId":"first","ownerConfirmed":true,"confirmedRecoveryClientId":"original"}]');
      expect(JSON.stringify(client.calls[1].args)).assertEqual('["session",{"expectedTailRecoveryId":"first"}]');
      expect(JSON.stringify(client.calls[2].args)).assertEqual('["session"]');
      expect(store.getProjection('session', 'device').tailRecoveryId).assertEqual('second');
      store.clearAll();
    });

    it('honors legacy continue only when the host has not declared a tail action', 0, () => {
      const raw = queueProjection('session') as Record<string, Object>;
      raw['errorRetryText'] = '';
      raw['errorCanContinue'] = true;
      expect(parseInputProjection(raw, 'session').hostCanContinueAfterError).assertTrue();
      const dismiss: Record<string, Object> = { 'id': 'tail', 'action': 'dismiss' };
      raw['tailRecovery'] = dismiss;
      expect(parseInputProjection(raw, 'session').hostCanContinueAfterError).assertFalse();
    });

    it('does not continue legacy errors that require configuration changes', 0, () => {
      const raw = queueProjection('session') as Record<string, Object>;
      raw['errorRetryText'] = '';
      raw['errorCanContinue'] = true;
      raw['error'] = '[IPC_ERROR] LAZY_CREATE_FAILED: [DEVICE_LINK_CONTROL_DISABLED] Turn on remote control';
      expect(parseInputProjection(raw, 'session').canContinueAfterError).assertFalse();
      raw['error'] = '[REMOTE_AGENT_INVALID] this conversation cannot be resumed on this computer.';
      expect(parseInputProjection(raw, 'session').canContinueAfterError).assertFalse();
      raw['error'] = 'Temporary upstream failure';
      expect(parseInputProjection(raw, 'session').canContinueAfterError).assertTrue();
    });

    it('labels a Pi resume timeout only while its original message remains first', 0, () => {
      const raw = queueProjection(
        'session', 0, 'LAZY_CREATE_FAILED: pi rpc timeout after 1000ms: switch_session') as Record<string, Object>;
      raw['pendingQueue'] = [queuedRow('{}')];
      const recovery: Record<string, Object> = { 'kind': 'queue-head', 'clientId': 'q' };
      raw['recovery'] = recovery;
      expect(parseInputProjection(raw, 'session').piRestoreTimeoutQueued).assertTrue();
      raw['pendingQueue'] = [queuedRow('{"clientId":"another"}'), queuedRow('{}')];
      expect(parseInputProjection(raw, 'session').piRestoreTimeoutQueued).assertFalse();
    });

    it('retained_parser_skips_bad_rows_and_limits_valid_generations_to_four', 0, () => {
      const raw: Record<string, Object> = {};
      raw['sessionId'] = 'session';
      const rows: Object[] = [];
      for (const id of ['bad', '1', '2', '3', '4', '5']) {
        const entry: Record<string, Object> = {};
        entry['item'] = queuedRow('{"clientId":"' + id + '"}');
        entry['generation'] = id === 'bad' ? '' : id;
        rows.push(entry);
      }
      raw['unsentInputs'] = rows;
      const projection = parseInputProjection(raw, '');
      expect(projection.unsentInputs.map(row => row.item.clientId).join(',')).assertEqual('1,2,3,4');
    });

    it('validates retained wire ID bounds, deduplicates and sanitizes received timestamps', 0, () => {
      const rows: Object[] = [];
      const ids = ['too-long-generation', 'x'.repeat(257), 'nan', 'nan', 'inf'];
      for (let i = 0; i < ids.length; i++) {
        const row: Record<string, Object> = {};
        row['item'] = queuedRow('{"clientId":' + JSON.stringify(ids[i]) + '}');
        row['generation'] = i === 0 ? 'x'.repeat(65) : (i === 2 ? '10' : '2');
        row['receivedAt'] = i === 2 ? Number.NaN : Number.POSITIVE_INFINITY;
        rows.push(row);
      }
      const payload = queueProjection('session') as Record<string, Object>;
      payload['unsentInputs'] = rows;
      const retained = parseInputProjection(payload, 'session').unsentInputs;
      expect(retained.map(row => row.item.clientId + ':' + row.generation + ':' + row.receivedAt).join(','))
        .assertEqual('nan:10:0,inf:2:0');
    });

    it('malformed_retained_write_reply_leaves_current_tile_until_authoritative_read', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((_device: string): boolean => true);
      store.handleProjectionPush(retainedProjection('g1'), 'device');
      const fallback = new QueueDeferredValue<Envelope>();
      client.delayedProjection = fallback;
      client.projectionResponse = queueResponse(JSON.parse('{}') as Object);
      const pending = store.mutateUnsent('device', 'session', 'held', 'g1', 'delete');
      await client.projectionRequested.promise;
      expect(store.getBubbles('session', 'device')[0].unsentGeneration).assertEqual('g1');
      fallback.resolve(queueResponse(retainedProjection('g2')));
      await pending;
      expect(store.getBubbles('session', 'device')[0].unsentGeneration).assertEqual('g2');
      store.clearAll();
    });

    it('cleared_session_does_not_read_back_after_old_retained_write_timeout', 0, async () => {
      const client = new UsageWaitQueueClient(), store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((_device: string): boolean => true);
      store.handleProjectionPush(retainedProjection('g1'), 'device');
      const held = new QueueDeferredValue<Envelope>(); client.delayedRemove = held;
      const pending = store.mutateUnsent('device', 'session', 'held', 'g1', 'retry');
      await store.mutateUnsent('device', 'session', 'held', 'g1', 'delete');
      store.clearSession('session', 'device');
      held.resolve(queueFailure('INVOKE_TIMEOUT', 'old write'));
      await pending;
      expect(client.calls.length).assertEqual(1);
      expect(store.getBubbles('session', 'device').length).assertEqual(0);
      store.clearAll();
    });

    it('late_removed_receipt_after_retry_does_not_hide_new_retained_generation_or_send_again', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      store.attach(client);
      store.setUnsentScope((device: string): boolean => device === 'device');
      store.handleProjectionPush(retainedProjection('old'), 'device');
      client.projectionResponse = queueResponse(queueProjection('session', 0, ''));
      await store.mutateUnsent('device', 'session', 'held', 'old', 'retry');
      const fresh = retainedProjection('new') as Record<string, Object>;
      fresh['inputDeliveryVersion'] = 1;
      fresh['deliveryReceipts'] = [JSON.parse('{"clientId":"held","state":"removed"}') as Object];
      store.handleProjectionPush(fresh, 'device');
      const rows = store.getBubbles('session', 'device');
      expect(rows.length).assertEqual(1);
      expect(rows[0].unsentGeneration).assertEqual('new');
      await store.retry('device', 'session', 'held');
      await store.mutateUnsent('device', 'session', 'held', 'old', 'retry');
      expect(client.calls.length).assertEqual(1);
      store.clearAll();
    });

    it('unknown_retained_mutation_fetches_current_projection_without_second_write', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      client.online = true;
      store.attach(client);
      store.setUnsentScope((_device: string): boolean => true);
      store.handleProjectionPush(retainedProjection('old'), 'device');
      client.removeFailure = new DlError('INVOKE_TIMEOUT', 'no reply', true);
      client.projectionResponse = queueResponse(retainedProjection('after'));
      try { await store.mutateUnsent('device', 'session', 'held', 'old', 'retry'); } catch (_error) {}
      expect(client.calls.filter((call: QueueInvokeCall): boolean => call.channel === 'maker:input:remove').length).assertEqual(1);
      expect(client.calls.filter((call: QueueInvokeCall): boolean => call.channel === 'maker:input:get-projection').length).assertEqual(1);
      expect(store.getBubbles('session', 'device')[0].unsentGeneration).assertEqual('after');
      store.clearAll();
    });

    // Unit #14119: production projection takes ownership of the exact original ID;
    // old/guest projections do not enable actions and stale generations cannot write.
    it('retained_input_owns_original_id_and_uses_null_wire_slot_only_for_current_generation', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      store.attach(client);
      const payload = queueProjection('session', 0, '') as Record<string, Object>;
      const retained: Record<string, Object> = {};
      retained['item'] = queuedRow('{"clientId":"held"}');
      retained['generation'] = 'g1';
      payload['pendingQueue'] = [queuedRow('{"clientId":"held"}')];
      payload['unsentInputs'] = [retained];
      store.handleProjectionPush(payload, 'device');
      expect(store.getBubbles('session', 'device')[0].phase === 'unsent').assertFalse();
      store.setUnsentScope((device: string): boolean => device === 'device');
      store.handleProjectionPush(payload, 'device');
      const bubbles = store.getBubbles('session', 'device');
      expect(bubbles.length).assertEqual(1);
      expect(bubbles[0].phase).assertEqual('unsent');
      await store.retry('device', 'session', 'held');
      await store.mutateUnsent('device', 'session', 'held', 'stale', 'delete');
      expect(client.calls.length).assertEqual(0);
      client.projectionResponse = queueResponse(queueProjection('session', 0, ''));
      await store.mutateUnsent('device', 'session', 'held', 'g1', 'retry');
      expect(client.calls.length).assertEqual(1);
      expect(client.calls[0].channel).assertEqual('maker:input:remove');
      expect(JSON.stringify(client.calls[0].args))
        .assertEqual('["session",null,{"unsentInput":{"action":"retry","clientId":"held","generation":"g1"}}]');
      expect(store.getBubbles('session', 'device').length).assertEqual(0);
      store.clearAll();
    });

    // Unit, #14119: a dismissed banner and a still-retryable queue head are independent.
    // Existing tests cover usage waits but not stop/clear projections without a visible error.
    it('stop_preserves_queue_and_boundary_captured_before_rewind', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = waitingQueue(client);
      const projection = queueProjection('session') as Record<string, Object>;
      projection['clearBoundaryMs'] = 20;
      store.handleProjectionPush(projection, 'device');
      const options = store.stopOptions('device', 'session');
      projection['clearBoundaryMs'] = 30;
      store.handleProjectionPush(projection, 'device');
      await store.stop('device', 'session', options);
      const sent = client.calls[0].args[1] as Record<string, Object>;
      expect(sent['keepQueue']).assertTrue();
      expect(sent['pauseQueue']).assertTrue();
      expect(sent['expectedClearBoundaryMs']).assertEqual(20);
      store.clearAll();
    });

    it('stop_then_clear_preserves_host_queue_head_without_enqueueing', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = waitingQueue(client);
      const state = queueProjection('session', 0, '') as Record<string, Object>;
      state['pendingQueue'] = [queuedRow('{"clientId":"failed-head"}'), queuedRow('{"clientId":"tail"}')];
      client.projectionResponse = queueResponse(state);
      await store.stop('device', 'session');
      await store.clearError('device', 'session');
      const current = store.getProjection('session', 'device');
      expect(current.error).assertEqual('');
      expect(current.errorRetryText).assertEqual('retry original message');
      expect(current.pendingQueue[0].clientId).assertEqual('failed-head');
      expect(current.pendingQueue[1].clientId).assertEqual('tail');
      await store.retryLastError('device', 'session');
      expect(client.calls.map((call: QueueInvokeCall): string => call.channel).join(','))
        .assertEqual('maker:input:stop,maker:input:clear-error,maker:input:retry-last-error');
      store.clearAll();
    });
    // Unit / 生产 updateDocument → update-content。旧版只写文本，现有用量/队列测试
    // 未覆盖同文案换图：一张旧图换成一张新图，既要发给 agent，也要能回显历史。
    it('replaces_image_without_changing_text_and_retains_other_files', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = new InputQueueStore();
      store.attach(client);
      const old = queuedRow('{"chatMessage":{"role":"user","images":[{"url":"old.png"}]},'
        + '"files":[{"id":"old","category":"image","path":"old.png"},{"id":"doc","path":"keep.pdf"}]}');
      const initial: Record<string, Object> = {};
      initial['sessionId'] = 'session';
      initial['pendingQueue'] = [old];
      store.handleProjectionPush(initial, 'device');
      const document = new SerializedComposerDocument();
      document.text = 'agent-only';
      const image = new RemoteImageRef();
      image.url = 'new.png';
      image.originalName = 'new.png';
      image.mimeType = 'image/png';
      const retained: RemoteSerializedAttachment[] = store.getProjection('session', 'device').pendingQueue[0].files;
      await store.updateDocument('device', 'session', 'q', document, [image], retained);
      const call = client.calls[0];
      expect(call.channel).assertEqual('maker:input:update-content');
      const payload = call.args[2] as Record<string, Object>;
      const outgoing = payload['files'] as Record<string, Object>[];
      expect(outgoing.map((file: Record<string, Object>): Object => file['path']).join(',')).assertEqual('new.png,keep.pdf');
      const content = JSON.parse(payload['persistedContent'] as string) as Record<string, Object>;
      const historyImages = content['images'] as Record<string, Object>[];
      expect(historyImages[0]['url']).assertEqual('new.png');
      const saved = store.getProjection('session', 'device').pendingQueue[0];
      expect(saved.clientId).assertEqual('q');
      expect(saved.text).assertEqual('agent-only');
      expect(saved.images[0].url).assertEqual('new.png');
    });
  });
  describe('v132UsageLimitQueue', () => {
    it('rejects_missing_and_malformed_wait_records', 0, () => {
      expect(readUsageLimitWait(undefined)).assertEqual(undefined);
      const invalid: Object[] = [JSON.parse('null') as Object, [], 'wait', 1000, true,
        JSON.parse('{}') as Object, JSON.parse('{"resumeAt":"1000"}') as Object,
        JSON.parse('{"resumeAt":null}') as Object];
      for (const value of invalid) expect(readUsageLimitWait(value)).assertEqual(undefined);
      expect(parseInputProjection(undefined, 'session').usageLimitWait).assertEqual(undefined);
      expect(parseInputProjection(queueProjection('session'), 'session').usageLimitWait).assertEqual(undefined);
    });

    it('accepts_only_finite_positive_milliseconds_without_local_deadline_filtering', 0, () => {
      const invalid: number[] = [0, -1, NaN, Infinity, -Infinity];
      for (const resumeAt of invalid) {
        const wait: Record<string, Object> = {};
        wait['resumeAt'] = resumeAt;
        expect(readUsageLimitWait(wait)).assertEqual(undefined);
      }
      for (const resumeAt of [1, 0.5, 1791800000000]) {
        const projection = parseInputProjection(queueProjection('session', resumeAt), 'session');
        expect(projection.usageLimitWait?.resumeAt).assertEqual(resumeAt);
      }
    });

    it('shows_wait_with_error_even_when_pending_queue_is_empty_and_never_resumes_locally', 0, () => {
      const client = new UsageWaitQueueClient();
      const store = waitingQueue(client);
      const projection = store.getProjection('session', 'device');
      expect(projection.pendingQueue.length).assertEqual(0);
      expect(shouldShowUsageLimitWait(projection.error, projection.usageLimitWait)).assertTrue();
      const state = store.getUsageLimitWaitState('session', 'device');
      expect(state.visible).assertTrue();
      expect(state.resumeAt).assertEqual(1000);
      expect(state.canCancel).assertTrue();
      expect(client.calls.length).assertEqual(0);
      store.clearAll();
    });

    it('hides_wait_without_error_and_avoids_calls_for_missing_wait_or_wrong_device', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = waitingQueue(client);
      await store.cancelUsageLimitWait('other-device', 'session');
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
      store.handleProjectionPush(queueProjection('session', 1000, ''), 'device');
      expect(store.getUsageLimitWaitState('session', 'device').visible).assertFalse();
      await store.cancelUsageLimitWait('device', 'session');
      store.handleProjectionPush(queueProjection('session'), 'device');
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertFalse();
      await store.cancelUsageLimitWait('device', 'session');
      expect(client.calls.length).assertEqual(0);
      store.clearAll();
    });

    it('reads_projection_after_success_and_preserves_host_error_and_retry_text', 0, async () => {
      const client = new UsageWaitQueueClient();
      const store = waitingQueue(client);
      let changed = 0;
      const unsubscribe = store.onChanged(() => { changed += 1; });
      await store.cancelUsageLimitWait('device', 'session');
      expect(client.calls.length).assertEqual(2);
      expect(client.calls[0].channel).assertEqual('maker:input:cancel-usage-limit-wait');
      expect(client.calls[0].deviceId).assertEqual('device');
      expect(client.calls[0].args.length).assertEqual(1);
      expect(client.calls[0].args[0]).assertEqual('session');
      expect(client.calls[1].channel).assertEqual('maker:input:get-projection');
      expect(client.calls[1].args.length).assertEqual(1);
      expect(client.calls[1].args[0]).assertEqual('session');
      expect(store.getProjection('session', 'device').usageLimitWait).assertEqual(undefined);
      expect(store.getProjection('session', 'device').error).assertEqual('usage limited');
      expect(store.getProjection('session', 'device').errorRetryText).assertEqual('retry original message');
      expect(store.getUsageLimitWaitState('session', 'device').cancelling).assertFalse();
      expect(changed >= 2).assertTrue();
      unsubscribe();
      store.clearAll();
    });

    it('accepts_void_cancellation_reply_but_does_not_clear_wait_optimistically', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.cancelResponse = queueResponse(undefined);
      client.projectionResponse = queueResponse(queueProjection('session', 2000));
      const store = waitingQueue(client);
      await store.cancelUsageLimitWait('device', 'session');
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(2000);
      expect(store.getUsageLimitWaitState('session', 'device').visible).assertTrue();
      store.clearAll();
    });

    it('coalesces_duplicate_clicks_and_keeps_wait_visible_until_readback', 0, async () => {
      const client = new UsageWaitQueueClient();
      const delayed = new QueueDeferredValue<Envelope>();
      client.delayedCancel = delayed;
      const store = waitingQueue(client);
      const cancelling = store.cancelUsageLimitWait('device', 'session');
      expect(store.getUsageLimitWaitState('session', 'device').cancelling).assertTrue();
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertFalse();
      await store.cancelUsageLimitWait('device', 'session');
      expect(client.calls.length).assertEqual(1);
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
      delayed.resolve(queueResponse(true));
      await cancelling;
      expect(client.calls.length).assertEqual(2);
      store.clearAll();
    });

    it('preserves_wait_on_explicit_false_and_accepted_false', 0, async () => {
      const replies: Object[] = [false, JSON.parse('{"accepted":false}') as Object];
      for (const reply of replies) {
        const client = new UsageWaitQueueClient();
        client.cancelResponse = queueResponse(reply);
        const store = waitingQueue(client);
        expect(await cancellationError(store)).assertEqual('USAGE_LIMIT_CANCEL_REJECTED');
        const state = store.getUsageLimitWaitState('session', 'device');
        expect(state.cancelError).assertEqual('USAGE_LIMIT_CANCEL_REJECTED');
        expect(state.visible).assertTrue();
        expect(state.canCancel).assertTrue();
        expect(client.calls.length).assertEqual(1);
        expect(store.getProjection('session', 'device').error).assertEqual('usage limited');
        store.clearAll();
      }
    });

    it('keeps_wait_and_exposes_transport_and_permission_failures_then_allows_retry', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.cancelResponse = queueFailure('FORBIDDEN', 'permission denied');
      const store = waitingQueue(client);
      expect((await cancellationError(store)).indexOf('FORBIDDEN') >= 0).assertTrue();
      expect(store.getUsageLimitWaitState('session', 'device').cancelError.indexOf('permission denied') >= 0)
        .assertTrue();
      expect(store.getUsageLimitWaitState('session', 'device').cancelSupported).assertTrue();
      client.cancelFailure = new DlError('TIMEOUT', 'cancel timed out', true);
      expect(await cancellationError(store)).assertEqual('cancel timed out');
      expect(store.getUsageLimitWaitState('session', 'device').cancelError).assertEqual('cancel timed out');
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
      client.cancelFailure = undefined;
      client.cancelResponse = queueResponse(true);
      await store.cancelUsageLimitWait('device', 'session');
      expect(store.getUsageLimitWaitState('session', 'device').cancelError).assertEqual('');
      expect(store.getProjection('session', 'device').usageLimitWait).assertEqual(undefined);
      store.clearAll();
    });

    it('hides_unsupported_cancel_for_only_the_current_device_connection', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.cancelFailure = new DlError('CHANNEL_NOT_ALLOWED', 'not allowed', false);
      const store = waitingQueue(client);
      await store.cancelUsageLimitWait('device', 'session');
      const state = store.getUsageLimitWaitState('session', 'device');
      expect(state.visible).assertTrue();
      expect(state.cancelSupported).assertFalse();
      expect(state.canCancel).assertFalse();
      expect(state.cancelError).assertEqual('');
      await store.cancelUsageLimitWait('device', 'session');
      expect(client.calls.length).assertEqual(1);
      store.handleProjectionPush(queueProjection('other-session', 1000), 'other-device');
      expect(store.getUsageLimitWaitState('other-session', 'other-device').canCancel).assertTrue();
      store.handleProjectionPush(queueProjection('same-device-session', 1000), 'device');
      expect(store.getUsageLimitWaitState('same-device-session', 'device').canCancel).assertFalse();
      client.epochs.set('device', 2);
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertTrue();
      store.clearAll();
    });

    it('recognizes_old_host_envelope_and_no_handler_without_hiding_permission_failures', 0, async () => {
      expect(usageLimitWaitCancelUnsupported('No handler registered for maker:input:cancel-usage-limit-wait'))
        .assertTrue();
      expect(usageLimitWaitCancelUnsupported('permission denied')).assertFalse();
      expect(usageLimitWaitCancelUnsupported('[FORBIDDEN] unsupported selection')).assertFalse();
      expect(usageLimitWaitCancelUnsupported('No handler registered for unrelated-channel')).assertFalse();
      const client = new UsageWaitQueueClient();
      client.cancelResponse = queueFailure('CHANNEL_NOT_ALLOWED', 'old host');
      const store = waitingQueue(client);
      await store.cancelUsageLimitWait('device', 'session');
      expect(store.getUsageLimitWaitState('session', 'device').cancelSupported).assertFalse();
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
      store.clearAll();
    });

    it('does_not_reuse_unsupported_state_after_account_clear_or_client_replacement', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.cancelResponse = queueFailure('CHANNEL_NOT_ALLOWED', 'old host');
      const store = waitingQueue(client);
      await store.cancelUsageLimitWait('device', 'session');
      store.clearAll();
      store.handleProjectionPush(queueProjection('session', 2000), 'device');
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertTrue();
      await store.cancelUsageLimitWait('device', 'session');
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertFalse();
      store.attach(new UsageWaitQueueClient());
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertTrue();
      store.clearAll();
    });

    it('retains_wait_and_visible_error_if_readback_fails_or_has_wrong_shape', 0, async () => {
      const replies: Envelope[] = [queueFailure('TIMEOUT', 'read timed out'), queueResponse(undefined),
        queueResponse(JSON.parse('{}') as Object), queueResponse(queueProjection('wrong-session'))];
      for (const reply of replies) {
        const client = new UsageWaitQueueClient();
        client.projectionResponse = reply;
        const store = waitingQueue(client);
        expect((await cancellationError(store)).length > 0).assertTrue();
        const state = store.getUsageLimitWaitState('session', 'device');
        expect(state.visible).assertTrue();
        expect(state.cancelError.length > 0).assertTrue();
        expect(state.canCancel).assertTrue();
        expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
        expect(store.getProjection('session', 'device').error).assertEqual('usage limited');
        store.clearAll();
      }
    });

    it('does_not_mark_cancel_unsupported_when_only_the_readback_channel_is_rejected', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.projectionResponse = queueFailure('CHANNEL_NOT_ALLOWED', 'projection unavailable');
      const store = waitingQueue(client);
      expect((await cancellationError(store)).indexOf('CHANNEL_NOT_ALLOWED') >= 0).assertTrue();
      expect(store.getUsageLimitWaitState('session', 'device').cancelSupported).assertTrue();
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(1000);
      store.clearAll();
    });

    it('discards_readback_that_arrives_after_a_new_authoritative_push', 0, async () => {
      const client = new UsageWaitQueueClient();
      const delayed = new QueueDeferredValue<Envelope>();
      client.delayedProjection = delayed;
      const store = waitingQueue(client);
      const cancelling = store.cancelUsageLimitWait('device', 'session');
      await client.projectionRequested.promise;
      store.handleProjectionPush(queueProjection('session', 3000, 'new limit'), 'device');
      delayed.resolve(queueResponse(queueProjection('session')));
      await cancelling;
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(3000);
      expect(store.getProjection('session', 'device').error).assertEqual('new limit');
      expect(store.getUsageLimitWaitState('session', 'device').cancelError).assertEqual('');
      store.clearAll();
    });

    it('discards_late_cancel_failure_after_the_wait_has_been_replaced', 0, async () => {
      const client = new UsageWaitQueueClient();
      const delayed = new QueueDeferredValue<Envelope>();
      client.delayedCancel = delayed;
      const store = waitingQueue(client);
      const cancelling = store.cancelUsageLimitWait('device', 'session');
      store.handleProjectionPush(queueProjection('session', 3000, 'new limit'), 'device');
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertFalse();
      await store.cancelUsageLimitWait('device', 'session');
      expect(client.calls.length).assertEqual(1);
      delayed.resolve(queueFailure('FORBIDDEN', 'old failure'));
      await cancelling;
      expect(store.getUsageLimitWaitState('session', 'device').cancelError).assertEqual('');
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(3000);
      store.clearAll();
    });

    // v1.3.5：对齐 maker-shared queueItemVisibleText。自动化、其他任务、插件代发的条目 text 是给 Agent 的原文，
    // 旧实现只认 session 来源，定时任务与插件会把 Agent 原文露给用户；粘贴段也未还原成折叠占位。
    it('shows_auto_sent_queue_items_by_their_visible_content', 0, () => {
      const display = (extra: string): string => queuedInputDisplayText(parseQueuedInputItem(queuedRow(extra))!);
      expect(display('{}')).assertEqual('agent-only');
      expect(display('{"origin":{"kind":"scheduler"}}')).assertEqual('shown');
      expect(display('{"sourcePlugin":{"pluginId":"cards"}}')).assertEqual('shown');
      expect(display('{"origin":{"kind":"session"},"persistedContent":""}')).assertEqual('');
      const envelope = JSON.stringify(JSON.stringify({ text: 'see LONG end' }));
      expect(display(`{"origin":{"kind":"scheduler"},"persistedContent":${envelope},`
        + '"chatMessage":{"role":"user","pastedTextRanges":[{"start":4,"end":8,"display":"[粘贴 1 行]"}]}}'))
        .assertEqual('see [粘贴 1 行] end');
      expect(display(`{"origin":{"kind":"scheduler"},"persistedContent":${envelope},`
        + '"chatMessage":{"role":"user","pastedTextRanges":[{"start":4,"end":99,"display":"x"}]}}'))
        .assertEqual('see LONG end');
    });

    // v1.3.5：对齐 Mobile unarchiveSessionAfterSend——只有电脑确认收到用户输入后，已归档任务才取消归档；
    // 这个事件是应用级取消归档的唯一触发点，发送失败不能触发。
    it('reports_only_accepted_user_input_for_unarchiving', 0, async () => {
      const client = new UsageWaitQueueClient();
      client.online = true;
      const store = new InputQueueStore();
      store.attach(client);
      store.activateSession('device', 'session');
      const accepted: string[] = [];
      store.onInputAccepted((deviceId: string, sessionId: string): void => {
        accepted.push(`${deviceId}/${sessionId}`);
      });
      const session = new RemoteSession();
      session.id = 'session';
      session.status = 'archived';
      const document = new SerializedComposerDocument();
      document.text = 'hello';
      client.enqueueFailure = new Error('INTERNAL_ERROR');
      await store.enqueueDocument('device', session, document, [], []).catch((): string => '');
      expect(accepted.length).assertEqual(0);
      client.enqueueFailure = undefined;
      await store.enqueueDocument('device', session, document, [], []);
      expect(accepted.join(',')).assertEqual('device/session');
    });

    it('discards_late_cancel_unsupported_after_account_switch_without_poisoning_new_scope', 0, async () => {
      const client = new UsageWaitQueueClient();
      const delayed = new QueueDeferredValue<Envelope>();
      client.delayedCancel = delayed;
      const store = waitingQueue(client);
      const cancelling = store.cancelUsageLimitWait('device', 'session');
      store.clearAll();
      store.handleProjectionPush(queueProjection('session', 3000), 'device');
      delayed.resolve(queueFailure('CHANNEL_NOT_ALLOWED', 'old account'));
      await cancelling;
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertTrue();
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(3000);
      expect(client.calls.length).assertEqual(1);
      store.clearAll();
    });

    it('does_not_send_old_account_cancellation_after_a_delayed_link_open', 0, async () => {
      const client = new UsageWaitQueueClient();
      const opened = new QueueDeferredValue<boolean>();
      const store = waitingQueue(client);
      store.setLinkOpener(async (_deviceId: string): Promise<void> => {
        await opened.promise;
      });
      const cancelling = store.cancelUsageLimitWait('device', 'session');
      store.clearAll();
      store.handleProjectionPush(queueProjection('session', 3000), 'device');
      opened.resolve(true);
      await cancelling;
      expect(client.calls.length).assertEqual(0);
      expect(store.getProjection('session', 'device').usageLimitWait?.resumeAt).assertEqual(3000);
      expect(store.getUsageLimitWaitState('session', 'device').canCancel).assertTrue();
      store.clearAll();
    });

    it('discards_readback_after_device_connection_change_session_clear_or_device_invalidation', 0, async () => {
      for (const boundary of ['connection', 'clear', 'invalidate', 'device-switch']) {
        const client = new UsageWaitQueueClient();
        const delayed = new QueueDeferredValue<Envelope>();
        client.delayedProjection = delayed;
        const store = waitingQueue(client);
        const cancelling = store.cancelUsageLimitWait('device', 'session');
        await client.projectionRequested.promise;
        if (boundary === 'connection') {
          client.epochs.set('device', 2);
          store.handleProjectionPush(queueProjection('session', 3000), 'device');
        } else if (boundary === 'clear') {
          store.clearSession('session', 'device');
          store.handleProjectionPush(queueProjection('session', 3000), 'device');
        } else if (boundary === 'invalidate') {
          store.invalidateDevice('device');
        } else {
          store.activateSession('other-device', 'session');
          store.handleProjectionPush(queueProjection('session', 3000), 'other-device');
        }
        delayed.resolve(queueResponse(queueProjection('session')));
        await cancelling;
        if (boundary === 'invalidate') {
          expect(store.getProjection('session', 'device').usageLimitWait).assertEqual(undefined);
        } else {
          const deviceId = boundary === 'device-switch' ? 'other-device' : 'device';
          expect(store.getProjection('session', deviceId).usageLimitWait?.resumeAt).assertEqual(3000);
          expect(store.getUsageLimitWaitState('session', deviceId).canCancel).assertTrue();
        }
        store.clearAll();
      }
    });
  });
}
