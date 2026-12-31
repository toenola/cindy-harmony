import { InteractionStore } from '../main/ets/core/interactions/InteractionStore';
import { RemoteReadRetries } from '../main/ets/core/messages/RemoteReadRetries';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { describe, expect, it } from '@ohos/hypium';
import { DlClient, DlClientOptions, DlInvokeOptions, DlOpenLinkOptions } from '../main/ets/core/device-link/DlClient';
import { Envelope, EnvelopeKind } from '../main/ets/core/device-link/DlProtocol';
import { LinkHarness, TestSocket } from './V132Link.test';
import { questionReadingNearEnd } from '../main/ets/core/messages/QuestionNavigation';
import { HistoryViewAdapter, parseHistoryProjection, QuestionReadingSection } from '../main/ets/core/messages/HistoryViewAdapter';
import {
  canApplyHistoryWorkPatch, hasHistoryWorkReference, historyDetailWindow, historyWorkReferenceIdentity,
  projectHistoryWorkPresentation,
} from '../main/ets/core/messages/HistoryWorkPresentation';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { SessionMessageCacheStore } from '../main/ets/core/messages/SessionMessageCacheStore';
import { formatHistoryWorkLine } from '../main/ets/core/messages/HistoryLinePresentation';
import { ComposerInputSession } from '../main/ets/core/messages/ComposerInputSession';
import { InputQueueStore } from '../main/ets/core/messages/InputQueueStore';
import { canFollowLatest, SendTailFollow } from '../main/ets/pages/TaskScrollState';
import { parseMessage, readBool, readStr, RemoteMessage } from '../main/ets/core/tasks/TaskModels';

class HistoryDeferred {
  reject: (reason: Error) => void = (_reason: Error): void => {};
  promise: Promise<Envelope>;
  resolve: (value: Envelope) => void = (_value: Envelope): void => {};
  constructor() {
    this.promise = new Promise<Envelope>((resolve, reject) => { this.resolve = resolve; this.reject = reject; });
  }
}

function historySuccess(value: Object): Envelope {
  const payload: Record<string, Object> = {};
  payload['ok'] = true;
  payload['result'] = value;
  const envelope = new Envelope();
  envelope.payload = payload;
  return envelope;
}

function historyUnavailable(): Envelope {
  const error: Record<string, Object> = {};
  error['code'] = 'CHANNEL_NOT_ALLOWED';
  error['message'] = 'old host';
  const payload: Record<string, Object> = {};
  payload['ok'] = false;
  payload['error'] = error;
  const envelope = new Envelope();
  envelope.payload = payload;
  return envelope;
}

function historySummary(revision: string = '1', first: string = 'a', last: string = 'z'): Record<string, Object> {
  const summary = JSON.parse('{"key":"work","startedAtMs":1000,"endedAtMs":2000,"isStreaming":true,'
    + '"messageCount":2,"toolCount":1,"model":"actual-child-model",'
    + '"lines":[{"kind":"thinking","key":"thought","text":"working"},'
    + '{"kind":"tool","key":"tool","toolName":"Bash","status":"running",'
    + '"descriptor":{"kind":"command","intent":"search","command":"rg foo"}}],'
    + '"artifacts":[{"path":"/work/output.txt","source":"tool","createdAt":"1970-01-01T00:00:02Z","ready":true}]}') as Record<string, Object>;
  summary['revision'] = revision;
  summary['firstMessageId'] = first;
  summary['lastMessageId'] = last;
  return summary;
}

function historyItem(summary: Record<string, Object>): Record<string, Object> {
  const item: Record<string, Object> = {};
  item['type'] = 'work';
  item['key'] = readStr(summary, 'key');
  item['summary'] = summary;
  return item;
}

function historyPage(summary: Record<string, Object>): Object {
  const page: Record<string, Object> = {};
  const items: Object[] = [historyItem(summary)];
  page['version'] = 1;
  page['items'] = items;
  page['hasMore'] = false;
  return page;
}

function historyPatch(summary: Record<string, Object>, baseRevision: string = '1'): Object {
  const patch: Record<string, Object> = {};
  patch['version'] = 1;
  patch['sessionId'] = 'session';
  patch['baseRevision'] = baseRevision;
  patch['item'] = historyItem(summary);
  return patch;
}

function historyPageWithMessages(summary: Record<string, Object>, messages: RemoteMessage[]): Object {
  const page = historyPage(summary) as Record<string, Object>;
  const source: Record<string, Object> = {};
  source['type'] = 'messages';
  source['key'] = 'visible';
  source['messages'] = messages;
  const items: Object[] = [source, historyItem(summary)];
  page['items'] = items;
  return page;
}

function historyRow(id: string, text: string = 'detail'): RemoteMessage {
  const raw: Record<string, Object> = {};
  raw['id'] = id;
  raw['clientId'] = id;
  raw['sessionId'] = 'session';
  raw['role'] = 'thinking';
  raw['createdAt'] = '1970-01-01T00:00:01Z';
  raw['content'] = text;
  return parseMessage(raw);
}

function historyTurn(id: string, steer: boolean = false): RemoteMessage {
  const row = historyRow(id);
  row.role = 'user';
  if (steer) row.agentMeta['delivery'] = 'steer';
  return row;
}

function lastViewBefore(client: HistoryMockDlClient): string {
  const views = client.calls.filter((call: DlInvokeOptions): boolean => call.channel === 'local-db:messages:view');
  return readStr(views[views.length - 1].args[1] as Record<string, Object>, 'before');
}

async function openQuestionSection(store: MessageStore, client: HistoryMockDlClient): Promise<QuestionReadingSection> {
  client.page = projectedRows(['901', '902'], 'live-before');
  store.attach(client);
  await store.openSession('device', 'session');
  client.aroundRows = [historyTurn('3'), historyRow('4'), historyTurn('5')];
  client.page = projectedRows(['3', '4'], 'section-before');
  const location = await store.locateQuestion('device', 'session', '3', (): boolean => true,
    (row: RemoteMessage): boolean => row.sessionId === 'session');
  if (location.section === null) throw new Error('EXPECTED_QUESTION_READING_SECTION');
  return location.section;
}

function historyDetails(rows: RemoteMessage[], cursor: string = ''): Object {
  const page: Record<string, Object> = {};
  page['version'] = 1;
  page['messages'] = rows;
  page['hasMore'] = cursor.length > 0;
  if (cursor) page['nextCursor'] = cursor;
  return page;
}

function projectedRows(ids: string[], before: string = ''): Object {
  const item: Record<string, Object> = {};
  item['type'] = 'messages';
  item['key'] = ids[0];
  item['messages'] = ids.map((id: string) => {
    const row = historyRow(id);
    row.createdAt = new Date(Number(id) * 1000).toISOString();
    return row;
  });
  const page: Record<string, Object> = {};
  page['version'] = 1;
  page['items'] = [item];
  page['hasMore'] = before.length > 0;
  if (before) page['nextCursor'] = before;
  return page;
}

function messageIds(messages: RemoteMessage[]): string {
  return messages.map((row: RemoteMessage) => row.id).join(',');
}

class HistoryRecordingCache extends SessionMessageCacheStore {
  messages: RemoteMessage[] = [];
  save(_deviceId: string, _sessionId: string, messages: RemoteMessage[], _hasMore: boolean = false): void {
    this.messages = messages;
  }
}

class HistoryMockDlClient extends DlClient {
  epoch: number = 1;
  supported: boolean = true;
  page: Object = historyPage(historySummary());
  rawPage: RemoteMessage[] = [historyRow('legacy')];
  aroundRows: RemoteMessage[] = [];
  aroundReplies: RemoteMessage[][] = [];
  calls: DlInvokeOptions[] = [];
  pageReplies: Promise<Envelope>[] = [];
  detailReplies: Promise<Envelope>[] = [];
  rejectView: boolean = false;
  rejectIntent: boolean = false;
  rejectDetails: boolean = false;
  subscriptionCount: number = 0;
  subscribeReply: Promise<Envelope> | undefined = undefined;
  constructor() { super(new DlClientOptions()); }
  connectionIdentity(_deviceId: string): string { return String(this.epoch); }
  supportsHistoryView(_deviceId: string): boolean { return this.supported; }
  async subscribe(_deviceId: string, _topics: string[], _timeout: number = 0): Promise<Envelope> {
    this.subscriptionCount += 1;
    return this.subscribeReply ?? historySuccess(true);
  }
  async unsubscribe(_deviceId: string, _topics: string[], _timeout: number = 0): Promise<Envelope> {
    return historySuccess(true);
  }
  invoke(_deviceId: string, options: DlInvokeOptions): Promise<Envelope> {
    this.calls.push(options);
    if (options.channel === 'local-db:messages:view') {
      return this.pageReplies.shift() ?? Promise.resolve(this.rejectView ? historyUnavailable() : historySuccess(this.page));
    }
    if (options.channel === 'local-db:messages:around-client-id') {
      return Promise.resolve(historySuccess(this.aroundReplies.shift() ?? this.aroundRows));
    }
    if (options.channel === 'local-db:messages:view-intent') {
      return Promise.resolve(this.rejectIntent ? historyUnavailable() : historySuccess(true));
    }
    if (options.channel === 'local-db:messages:work-details') {
      return this.detailReplies.shift() ?? Promise.resolve(this.rejectDetails ? historyUnavailable()
        : historySuccess(historyDetails([historyRow('a'), historyRow('z')])));
    }
    return Promise.resolve(historySuccess(options.channel === 'local-db:messages:list' ? this.rawPage : false));
  }
}

class RunStartQueueClient extends HistoryMockDlClient {
  queue: Object = [];
  invoke(deviceId: string, options: DlInvokeOptions): Promise<Envelope> {
    if (options.channel !== 'maker:input:get-projection') return super.invoke(deviceId, options);
    options.preSend?.();
    this.calls.push(options);
    const projection: Record<string, Object> = { 'sessionId': 'session', 'pendingQueue': this.queue };
    return Promise.resolve(historySuccess(projection));
  }
  queueReads(): number {
    return this.calls.filter((call: DlInvokeOptions): boolean => call.channel === 'maker:input:get-projection').length;
  }
}

class HistoryRetrySteps extends RemoteReadRetries {
  private nextId: number = 0;
  private pending: Map<number, () => void> = new Map();

  protected startTimer(run: () => void, _delay: number): number {
    this.pending.set(++this.nextId, run);
    return this.nextId;
  }

  protected stopTimer(id: number): void {
    this.pending.delete(id);
  }

  async advance(): Promise<void> {
    const pending = this.pending;
    this.pending = new Map();
    pending.forEach((run: () => void): void => run());
    await historySettle();
  }
}

class LifecycleHistoryClient extends HistoryMockDlClient {
  topics: string[] = [];
  releaseReply: Promise<Envelope> | undefined = undefined;
  connectionStatus: string = 'online';
  getStatus(_deviceId: string = ''): string { return this.connectionStatus; }
  async subscribe(deviceId: string, topics: string[]): Promise<Envelope> {
    this.topics.push('+' + deviceId + '/' + topics.join(','));
    return super.subscribe(deviceId, topics);
  }
  async unsubscribe(deviceId: string, topics: string[]): Promise<Envelope> {
    this.topics.push('-' + deviceId + '/' + topics.join(','));
    return this.releaseReply ?? historySuccess(true);
  }
}

class RecoveringHistoryClient extends LifecycleHistoryClient {
  linked: boolean = true;
  running: boolean = false;

  async subscribe(deviceId: string, topics: string[]): Promise<Envelope> {
    if (!this.linked) throw new Error('LINK_NOT_OPEN');
    return super.subscribe(deviceId, topics);
  }

  async invoke(deviceId: string, options: DlInvokeOptions): Promise<Envelope> {
    if (!this.linked) throw new Error('LINK_NOT_OPEN');
    if (options.channel === 'maker:session-in-turn') return historySuccess(this.running);
    if (options.channel === 'maker:get-pending-interactions') {
      return historySuccess(JSON.parse('[{"request":{"requestId":"next","kind":"permission"}}]') as Object);
    }
    return super.invoke(deviceId, options);
  }
}

class HistoryHost {
  capabilities: string[] | undefined = ['history-view-v1'];
  appOpen: boolean = true;
  viewAllowed: boolean = true;
  pages: Object[] = [];
  rows: RemoteMessage[] = [];
  channels: string[] = [];
  private socket: TestSocket;
  private answered: number = 0;
  constructor(socket: TestSocket) { this.socket = socket; }

  async open(client: DlClient): Promise<void> {
    await this.serve(client.openLink('device', new DlOpenLinkOptions()));
  }

  async serve<T>(work: Promise<T>): Promise<T> {
    let settled = false;
    const settle = (): void => { settled = true; };
    void work.then(settle, settle);
    while (!settled) {
      this.answer();
      await new Promise<void>((resolve: () => void) => { setTimeout(resolve, 0); });
    }
    return work;
  }

  private answer(): void {
    while (this.answered < this.socket.sent.length) {
      const request = this.socket.sent[this.answered++];
      if (request.kind === EnvelopeKind.LINK_OPEN) {
        const accept: Record<string, Object> = {};
        if (this.capabilities !== undefined) accept['capabilities'] = this.capabilities;
        this.socket.receive(EnvelopeKind.LINK_ACCEPT, accept, request.id, 'device');
      } else if (request.kind === EnvelopeKind.INVOKE) {
        const channel = readStr(request.payload as Record<string, Object>, 'channel');
        this.channels.push(channel);
        this.socket.receive(EnvelopeKind.INVOKE_RESULT, this.reply(channel).payload as Object, request.id, 'device');
      }
    }
  }

  private reply(channel: string): Envelope {
    if (!this.appOpen) {
      const reply = historyUnavailable();
      const error = (reply.payload as Record<string, Object>)['error'] as Record<string, Object>;
      error['code'] = 'IPC_ERROR';
      error['message'] = 'CINDY_UPSTREAM_DISCONNECTED';
      return reply;
    }
    if (channel === 'local-db:messages:view') {
      return this.viewAllowed ? historySuccess(this.pages.shift() as Object) : historyUnavailable();
    }
    return historySuccess(channel === 'local-db:messages:list' ? this.rows : false);
  }
}

async function historyWaitForCalls(client: HistoryMockDlClient, channel: string, count: number): Promise<void> {
  for (let attempt = 0; attempt < 80; attempt++) {
    if (client.calls.filter((call: DlInvokeOptions) => call.channel === channel).length >= count) return;
    await Promise.resolve();
  }
  expect(client.calls.filter((call: DlInvokeOptions) => call.channel === channel).length >= count).assertTrue();
}

async function historySettle(): Promise<void> {
  for (let attempt = 0; attempt < 40; attempt++) await Promise.resolve();
}

export default function v132HistoryTests(): void {
  describe('v132History', () => {
    it('keeps a distant question section separate from the live projection and its cursor', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = projectedRows(['901', '902'], 'live-before');
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      client.aroundRows = [historyRow('3'), historyRow('4'), historyRow('5')];
      client.page = projectedRows(['2', '3', '4'], 'section-before');
      const current = (): boolean => true;
      const visible = (row: RemoteMessage): boolean => row.sessionId === 'session';
      const location = await store.locateQuestion('device', 'session', '3', current, visible);
      const section = location.section;
      if (section === null) throw new Error('EXPECTED_QUESTION_READING_SECTION');
      expect(messageIds(section.messages)).assertEqual('2,3,4');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('901,902');
      const around = client.calls.find((call: DlInvokeOptions): boolean => call.channel === 'local-db:messages:around-client-id');
      expect((around?.args[2] as Record<string, Object>)['radius']).assertEqual(20);
      const latestView = (): DlInvokeOptions => {
        const views = client.calls.filter((call: DlInvokeOptions): boolean => call.channel === 'local-db:messages:view');
        return views[views.length - 1];
      };
      expect(readStr(latestView().args[1] as Record<string, Object>, 'before')).assertEqual('5');

      client.page = projectedRows(['1']);
      expect(await store.loadOlderQuestionSection(section, current)).assertTrue();
      expect(messageIds(section.messages)).assertEqual('1,2,3,4');
      expect(readStr(latestView().args[1] as Record<string, Object>, 'before')).assertEqual('section-before');

      const row = historyRow('903', 'new message');
      row.createdAt = new Date(903_000).toISOString();
      const created: Record<string, Object> = { 'sessionId': 'session', 'message': row };
      store.handleSessionPush('device', 'local-db:messages:created', created);
      expect(messageIds(section.messages)).assertEqual('1,2,3,4');
      const calls = client.calls.length;
      const live = await store.locateQuestion('device', 'session', '903', current, visible);
      expect(live.found).assertTrue();
      expect(live.section).assertEqual(null);
      expect(client.calls.length).assertEqual(calls);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('901,902,903');

      client.page = projectedRows(['900']);
      await store.loadOlder('device', 'session');
      expect(readStr(latestView().args[1] as Record<string, Object>, 'before')).assertEqual('live-before');
      await store.closeSession('session', 'device');
    });

    it('ends a question section at a turn start and skips steering rows', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = projectedRows(['901', '902'], 'live-before');
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      client.aroundReplies = [[historyTurn('3'), historyRow('4')], [historyRow('4'), historyTurn('5', true), historyTurn('6')]];
      client.page = projectedRows(['3', '4', '5'], 'section-before');
      const location = await store.locateQuestion('device', 'session', '3', (): boolean => true,
        (row: RemoteMessage): boolean => row.sessionId === 'session');
      expect(location.section !== null).assertTrue();
      expect(lastViewBefore(client)).assertEqual('6');
      const arounds = client.calls.filter((call: DlInvokeOptions): boolean => call.channel === 'local-db:messages:around-client-id');
      expect(arounds.length).assertEqual(2);
      expect(arounds[1].args[1] as string).assertEqual('4');
      expect((arounds[1].args[2] as Record<string, Object>)['radius']).assertEqual(200);
      await store.closeSession('session', 'device');
    });

    it('extends a question section downward until the live messages contain it', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      const section = await openQuestionSection(store, client);
      const current = (): boolean => true;
      client.aroundRows = [historyRow('4'), historyTurn('5'), historyRow('6'), historyTurn('7')];
      client.page = projectedRows(['3', '4', '5', '6'], 'other-before');
      expect(await store.extendQuestionSection(section, current)).assertEqual('extended');
      expect(lastViewBefore(client)).assertEqual('7');
      expect(messageIds(section.messages)).assertEqual('3,4,5,6');
      expect(section.nextCursor).assertEqual('section-before');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('901,902');

      client.aroundRows = [historyRow('6')];
      client.pageReplies = [Promise.resolve(historySuccess(projectedRows(['5', '6', '7'], 'live-5'))),
        Promise.resolve(historySuccess(projectedRows(['2', '3', '4'], 'live-2')))];
      expect(await store.extendQuestionSection(section, current)).assertEqual('connected');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('2,3,4,5,6,7,901,902');
      expect(messageIds(section.messages)).assertEqual('3,4,5,6');
      await store.closeSession('session', 'device');
    });

    it('stops extending when the following page does not join and the live history has no more', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      const section = await openQuestionSection(store, client);
      client.aroundRows = [historyRow('4'), historyTurn('5'), historyRow('6'), historyTurn('7')];
      client.pageReplies = [Promise.resolve(historySuccess(projectedRows(['5', '6'], 'other-before'))),
        Promise.resolve(historySuccess(projectedRows(['8'])))];
      expect(await store.extendQuestionSection(section, (): boolean => true)).assertEqual('stopped');
      expect(messageIds(section.messages)).assertEqual('3,4');
      await store.closeSession('session', 'device');
    });

    it('drops a following page that arrives after the task closed', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      const section = await openQuestionSection(store, client);
      client.aroundRows = [historyRow('4'), historyTurn('5'), historyRow('6'), historyTurn('7')];
      const late = new HistoryDeferred();
      client.pageReplies.push(late.promise);
      const extending = store.extendQuestionSection(section, (): boolean => true);
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      await store.closeSession('session', 'device');
      late.resolve(historySuccess(projectedRows(['3', '4', '5', '6'])));
      expect(await extending).assertEqual('stopped');
      expect(messageIds(section.messages)).assertEqual('3,4');
    });

    it('rejects a following page whose shared work range changed', 0, () => {
      const page = parseHistoryProjection(historyPage(historySummary()), 'session');
      const section = new QuestionReadingSection('device', 'session', 'lease', page);
      const grown = historySummary();
      grown['messageCount'] = 99;
      const next = parseHistoryProjection(historyPage(grown), 'session');
      next.messages.push(historyTurn('next'));
      expect(section.appendFollowing(next)).assertFalse();
      const same = parseHistoryProjection(historyPage(historySummary()), 'session');
      same.messages.push(historyTurn('next'));
      expect(section.appendFollowing(same)).assertTrue();
      expect(section.messages.length).assertEqual(same.messages.length);
    });

    it('asks for newer messages only within one viewport of the section end', 0, () => {
      expect(questionReadingNearEnd(900, 700, 800)).assertTrue();
      expect(questionReadingNearEnd(900, 701, 800)).assertFalse();
      expect(questionReadingNearEnd(100, 200, 800)).assertTrue();
      expect(questionReadingNearEnd(0, 0, 800)).assertFalse();
      expect(questionReadingNearEnd(100, 200, 0)).assertFalse();
    });

    it('does not splice around rows into a projection when the question section lacks its target', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = projectedRows(['901', '902'], 'live-before');
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      client.aroundRows = [historyRow('3'), historyRow('4')];
      client.page = projectedRows(['2']);
      const location = await store.locateQuestion('device', 'session', '3', (): boolean => true,
        (row: RemoteMessage): boolean => row.sessionId === 'session');
      expect(location.found).assertFalse();
      expect(location.section).assertEqual(null);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('901,902');
      await store.closeSession('session', 'device');
    });

    it('rejects a late question section page after leaving the task', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = projectedRows(['901', '902'], 'live-before');
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      client.aroundRows = [historyRow('3'), historyRow('4')];
      client.page = projectedRows(['2', '3'], 'section-before');
      const current = (): boolean => true;
      const stopped = await store.locateQuestion('device', 'session', '3', current, (row: RemoteMessage): boolean =>
        row.sessionId === 'session');
      const section = stopped.section;
      if (section === null) throw new Error('EXPECTED_QUESTION_READING_SECTION');
      const late = new HistoryDeferred();
      client.pageReplies.push(late.promise);
      const loading = store.loadOlderQuestionSection(section, current);
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      await store.closeSession('session', 'device');
      late.resolve(historySuccess(projectedRows(['1'])));
      expect(await loading).assertFalse();
      expect(messageIds(section.messages)).assertEqual('2,3');
      expect(section.nextCursor).assertEqual('section-before');
    });

    it('resumes_retained_projection_before_the_oldest_page', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore(new HistoryRecordingCache());
      store.attach(client);
      const lease = store.retainResidentSession('device', 'session');
      client.page = projectedRows(['7', '8'], '7');
      await store.openSession('device', 'session');
      client.page = projectedRows(['5', '6'], '5');
      await store.loadOlder('device', 'session');
      client.page = projectedRows(['3', '4'], '3');
      await store.loadOlder('device', 'session');
      await store.closeSession('session', 'device');
      client.page = projectedRows(['7', '8'], '7');
      await store.openSession('device', 'session');
      client.page = projectedRows(['1', '2']);
      await store.loadOlder('device', 'session');
      const views = client.calls.filter((call: DlInvokeOptions) => call.channel === 'local-db:messages:view');
      expect(readStr(views[views.length - 1].args[1] as Record<string, Object>, 'before')).assertEqual('3');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,2,3,4,5,6,7,8');
      expect(store.hasMore('session', 'device')).assertFalse();
      store.releaseResidentSession(lease);
      await store.closeSession('session', 'device');
    });
    it('rejects_changes_from_the_sent_editor_but_accepts_new_typing_and_identical_paste', 0, () => {
      const input = new ComposerInputSession();
      let draft = '';
      const change = (revision: number, text: string): void => {
        if (input.accepts(revision)) draft = text;
      };
      const next = input.advance();
      change(0, '之前的输入');
      expect(draft).assertEqual('');
      change(next, '新输入');
      change(0, '之前的输入，');
      expect(draft).assertEqual('新输入');
      change(next, '之前的输入，');
      expect(draft).assertEqual('之前的输入，');
    });
    it('follows_accepted_input_after_layout_until_the_next_history_gesture', 0, () => {
      const follow = new SendTailFollow();
      expect(follow.ready(true, false, false)).assertFalse();
      follow.accepted('sent', 'prior');
      follow.observeReply('prior', 'old');
      follow.observeReply('continued', 'old');
      expect(follow.ready(true, true, false)).assertFalse();
      expect(follow.ready(true, false, true)).assertFalse();
      expect(follow.ready(true, false, false)).assertTrue();
      follow.observeReply('answer', 'sent');
      expect(follow.active).assertFalse();
      follow.accepted('second', 'answer');
      expect(follow.active).assertTrue();
      follow.review();
      expect(follow.ready(true, false, false)).assertFalse();
    });
    it('keeps_an_accepted_input_at_its_anchor_after_the_ten_second_read_until_history_arrives', 0, async () => {
      const queue = new InputQueueStore();
      let expire = (): void => {};
      let reads = 0;
      queue.scheduleSettlingRead = (callback: () => void, delay: number): number => {
        expect(delay).assertEqual(10000);
        expire = callback;
        return 0;
      };
      queue.refreshSettlingHistory = async (device: string, session: string): Promise<boolean> => {
        expect(device).assertEqual('device');
        expect(session).assertEqual('session');
        reads++;
        return false;
      };
      const session = new RemoteSession();
      session.id = 'session';
      queue.seedOptimisticText('device', session, 'hello', [], 'sent');
      queue.handleProjectionPush(JSON.parse('{"sessionId":"session","pendingQueue":[]}') as Object, 'device');
      const first = historyRow('X'), last = historyRow('Y');
      const text = historyRow('streaming-text-session');
      const merge = (rows: RemoteMessage[]): string => messageIds(queue.mergeSettlingMessages('device', 'session', rows));
      expect(merge([first, text])).assertEqual('X,streaming-text-session,sent');
      expire();
      await historySettle();
      expect(reads).assertEqual(1);
      expect(merge([first, last])).assertEqual('X,Y,sent');
      const reply = historyRow('new');
      reply.isStreaming = true;
      expect(merge([first, last, reply])).assertEqual('X,Y,sent,new');
      expect(merge([first, reply])).assertEqual('X,sent,new');
      const sent = historyRow('2');
      sent.clientId = 'sent';
      queue.setDeliveredClientIds('session', new Set<string>(['sent']), 'device');
      expect(merge([first, last, sent, reply])).assertEqual('X,Y,2,new');
      expect(queue.getBubbles('session', 'device').length).assertEqual(0);
      queue.seedOptimisticText('device', session, 'next', [], 'cleared');
      queue.handleProjectionPush(JSON.parse('{"sessionId":"session","pendingQueue":[]}') as Object, 'device');
      const tool = historyRow('streaming-result-call');
      tool.role = 'tool_result';
      tool.toolUseId = 'call';
      expect(merge([tool])).assertEqual('streaming-result-call,cleared');
      tool.id = 'stored';
      tool.clientId = 'stored';
      expect(merge([tool, reply])).assertEqual('stored,cleared,new');
      queue.seedOptimisticText('device', session, 'more', [], 'second');
      queue.handleProjectionPush(JSON.parse('{"sessionId":"session","pendingQueue":[]}') as Object, 'device');
      expect(merge([])).assertEqual('cleared,second');
      expect(merge([last])).assertEqual('Y,cleared,second');
      expect(merge([last, reply])).assertEqual('Y,cleared,second,new');
      reply.agentMeta['replyToClientId'] = 'cleared';
      expect(merge([first, reply])).assertEqual('X,cleared,second,new');
      const cleared: Record<string, Object> = {};
      cleared['sessionId'] = 'session';
      cleared['clearBoundaryMs'] = Date.now();
      cleared['pendingQueue'] = new Array<Object>();
      queue.handleProjectionPush(cleared, 'device');
      expect(queue.mergeSettlingMessages('device', 'session', []).length).assertEqual(0);
      queue.clearAll();
    });
    it('expires_other_devices_inputs_and_retires_withdrawn_heads_even_after_dispatch', 0, () => {
      const queue = new InputQueueStore();
      let expire = (): void => {};
      queue.scheduleSettlingRead = (callback: () => void, delay: number): number => {
        expire = callback;
        return 0;
      };
      const pending = JSON.parse('{"sessionId":"session","pendingQueue":[{"clientId":"other","text":"hello","persistedContent":"hello","model":"m","workingDir":"w","createOpts":{},"chatMessage":{"role":"user","createdAt":"2026-01-01T00:00:00Z"}}]}') as Object;
      const drained = JSON.parse('{"sessionId":"session","pendingQueue":[]}') as Object;
      const withdrawn = JSON.parse('{"sessionId":"session","pendingQueue":[],"withdrawnQueueClientIds":["other"]}') as Object;
      queue.handleProjectionPush(pending, 'device');
      queue.handleProjectionPush(withdrawn, 'device');
      expect(queue.getBubbles('session', 'device').length).assertEqual(0);
      queue.handleProjectionPush(pending, 'device');
      queue.handleProjectionPush(drained, 'device');
      expect(messageIds(queue.mergeSettlingMessages('device', 'session', []))).assertEqual('other');
      expect(messageIds(queue.mergeSettlingMessages('device', 'session', [historyRow('1')]))).assertEqual('1,other');
      queue.handleProjectionPush(withdrawn, 'device');
      expect(queue.getBubbles('session', 'device').length).assertEqual(0);
      queue.handleProjectionPush(pending, 'device');
      queue.handleProjectionPush(drained, 'device');
      expect(queue.getBubbles('session', 'device').length).assertEqual(1);
      expire();
      expect(queue.getBubbles('session', 'device').length).assertEqual(0);
      queue.clearAll();
    });
    it('heals_the_current_session_when_peer_identity_changes_during_projection', 0, async () => {
      const client = new RecoveringHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      client.page = projectedRows(['1']);
      await store.openSession('device', 'session');
      const pending = new HistoryDeferred();
      client.pageReplies.push(pending.promise);
      store.setForeground(false);
      await historySettle();
      store.setForeground(true);
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      client.epoch++;
      client.page = projectedRows(['1', '3']);
      client.running = true;
      pending.resolve(historySuccess(projectedRows(['1', '2'])));
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,3');
      expect(store.isSessionRunning('session', 'device')).assertTrue();
      await store.closeSession('session', 'device');
    });

    it('replaces_old_retry_timers_when_a_peer_lease_changes', 0, async () => {
      const client = new RecoveringHistoryClient();
      const retries = new HistoryRetrySteps([250]);
      const store = new MessageStore(new HistoryRecordingCache(), retries);
      store.attach(client);
      client.page = projectedRows(['1']);
      await store.openSession('device', 'session');
      client.linked = false;
      await store.resubscribeAndHeal('device', 'session');
      client.epoch++;
      store.invalidatePeerLiveTailTrust('device');
      await store.resubscribeAndHeal('device', 'session');
      await historySettle();
      client.linked = true;
      client.page = projectedRows(['1', '4']);
      await retries.advance();
      expect(client.subscriptionCount).assertEqual(2);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,4');
      await store.closeSession('session', 'device');
    });

    it('refreshes_running_state_when_subscription_recovers_on_retry', 0, async () => {
      const client = new RecoveringHistoryClient();
      const retries = new HistoryRetrySteps([250]);
      const store = new MessageStore(new HistoryRecordingCache(), retries);
      store.attach(client);
      await store.openSession('device', 'session');
      client.linked = false;
      await store.resubscribeAndHeal('device', 'session');
      await historySettle();
      client.linked = true;
      client.running = true;
      await retries.advance();
      expect(store.isSessionRunning('session', 'device')).assertTrue();
      await store.closeSession('session', 'device');
    });

    it('restores_pending_cards_when_the_peer_returns_after_the_last_retry', 0, async () => {
      const client = new RecoveringHistoryClient();
      const retries = new HistoryRetrySteps();
      const cards = new InteractionStore(retries);
      cards.attach(client);
      cards.activateSession('device', 'session');
      client.linked = false;
      await cards.resyncActiveSessions();
      for (let i = 0; i < 3; i++) await retries.advance();
      client.linked = true;
      client.epoch++;
      cards.recoverPeerReads('other');
      await historySettle();
      expect(cards.getPending('session', 'device').length).assertEqual(0);
      cards.recoverPeerReads('device');
      await historySettle();
      expect(cards.getPending('session', 'device').length).assertEqual(1);
      cards.deactivateSession('device', 'session');
    });

    it('recovers_an_open_session_when_link_accept_follows_exhausted_retries', 0, async () => {
      const client = new RecoveringHistoryClient();
      const retries = new HistoryRetrySteps([250, 500, 1000, 2000, 3000]);
      const store = new MessageStore(new HistoryRecordingCache(), retries);
      store.attach(client);
      client.page = projectedRows(['1']);
      await store.openSession('device', 'session');
      store.setForeground(false);
      await historySettle();
      client.linked = false;
      store.setForeground(true);
      await historySettle();
      for (let i = 0; i < 5; i++) await retries.advance();
      client.linked = true;
      client.epoch++;
      client.page = projectedRows(['1', '5']);
      client.running = true;
      store.recoverPeerReads('other');
      await historySettle();
      expect(client.subscriptionCount).assertEqual(1);
      store.recoverPeerReads('device');
      await retries.advance();
      expect(client.subscriptionCount).assertEqual(2);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,5');
      expect(store.isSessionRunning('session', 'device')).assertTrue();
      await store.closeSession('session', 'device');
    });

    it('recovers a visible session interrupted before its first subscription', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const oldLink = new HistoryDeferred();
      let linkCalls = 0;
      store.setLinkOpener(async (): Promise<void> => {
        if (++linkCalls === 1) await oldLink.promise;
      });
      const pending = store.openSession('device', 'session');
      await historySettle();
      store.setForeground(false);
      client.connectionStatus = 'connecting';
      store.invalidateOwnerLiveTailTrust();
      store.setForeground(true);
      client.connectionStatus = 'online'; client.epoch++;
      client.page = projectedRows(['1', '5']);
      store.resubscribeAll(true);
      await historySettle();
      expect(client.subscriptionCount).assertEqual(1);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,5');
      expect(store.loadFailed('session', 'device')).assertFalse();
      oldLink.resolve(historySuccess(true));
      expect(await pending).assertFalse();
      expect(client.subscriptionCount).assertEqual(1);
      await store.closeSession('session', 'device');
    });

    it('keeps an interrupted empty initial load pending until the connection attempt fails', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const link = new HistoryDeferred();
      store.setLinkOpener(async (): Promise<void> => { await link.promise; });
      const opening = store.openSession('device', 'session');
      await historySettle();
      store.setForeground(false);
      client.connectionStatus = 'connecting';
      store.invalidateOwnerLiveTailTrust();
      store.setForeground(true);
      link.resolve(historySuccess(true));
      expect(await opening).assertFalse();
      expect(store.isSessionSyncing('device', 'session')).assertTrue();
      expect(store.loadFailed('session', 'device')).assertFalse();
      store.failSessionsAwaitingOwnerConnection();
      expect(store.isSessionSyncing('device', 'session')).assertFalse();
      expect(store.historySyncedForRead('device', 'session')).assertFalse();
      expect(store.loadFailed('session', 'device')).assertTrue();
      expect(store.getMessages('session', 'device').length).assertEqual(0);
      await store.closeSession('session', 'device');
    });

    it('loads an interrupted empty session on online without reporting failure while connecting', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const link = new HistoryDeferred();
      store.setLinkOpener(async (): Promise<void> => { await link.promise; });
      const opening = store.openSession('device', 'session');
      await historySettle();
      store.setForeground(false);
      client.connectionStatus = 'connecting';
      store.invalidateOwnerLiveTailTrust();
      store.setForeground(true);
      link.resolve(historySuccess(true));
      expect(await opening).assertFalse();
      expect(store.isSessionSyncing('device', 'session')).assertTrue();
      expect(store.loadFailed('session', 'device')).assertFalse();
      client.connectionStatus = 'online';
      client.page = projectedRows(['1']);
      store.resubscribeAll(true);
      await historySettle();
      expect(store.isSessionSyncing('device', 'session')).assertFalse();
      expect(store.loadFailed('session', 'device')).assertFalse();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1');
      expect(client.subscriptionCount).assertEqual(1);
      await store.closeSession('session', 'device');
    });

    it('joins concurrent open and recovery without duplicating subscription or history', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const link = new HistoryDeferred();
      store.setLinkOpener(async (): Promise<void> => { await link.promise; });
      client.page = projectedRows(['1']);
      const opening = store.openSession('device', 'session');
      const recovery = store.resubscribeAndHeal('device', 'session');
      const secondOpen = store.openSession('device', 'session');
      expect(store.isSessionSyncing('device', 'session')).assertTrue();
      link.resolve(historySuccess(true));
      expect(await opening).assertTrue();
      expect(await secondOpen).assertTrue();
      await recovery;
      expect(client.subscriptionCount).assertEqual(1);
      expect(client.calls.filter((call: DlInvokeOptions): boolean => call.channel === 'local-db:messages:view').length).assertEqual(1);
      await store.closeSession('session', 'device');
    });

    it('leaves the empty initial load pending until its replacement reports failure', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const oldLink = new HistoryDeferred(), newLink = new HistoryDeferred();
      let first = true;
      store.setLinkOpener(async (): Promise<void> => {
        const link = first ? oldLink : newLink;
        first = false;
        await link.promise;
      });
      const opening = store.openSession('device', 'session');
      await historySettle();
      store.invalidateOwnerLiveTailTrust();
      const recovery = store.resubscribeAndHeal('device', 'session');
      const joinedOpen = store.openSession('device', 'session');
      oldLink.reject(new Error('LINK_NOT_OPEN'));
      expect(await opening).assertFalse();
      expect(store.loadFailed('session', 'device')).assertFalse();
      expect(store.isSessionSyncing('device', 'session')).assertTrue();
      newLink.reject(new Error('PERMISSION_DENIED'));
      await recovery;
      expect(await joinedOpen).assertFalse();
      expect(store.isSessionSyncing('device', 'session')).assertFalse();
      expect(store.loadFailed('session', 'device')).assertTrue();
      await store.closeSession('session', 'device');
    });

    it('recovers_after_foreground_before_online_across_reconnects_with_unresolved_requests', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      client.page = projectedRows(['1']);
      await store.openSession('device', 'session');
      store.setForeground(false);
      await historySettle();
      client.connectionStatus = 'connecting';
      store.invalidateOwnerLiveTailTrust();
      store.setForeground(true);
      expect(client.subscriptionCount).assertEqual(1);
      const old = new HistoryDeferred();
      client.pageReplies.push(old.promise);
      client.subscribeReply = old.promise;
      client.connectionStatus = 'online';
      store.resubscribeAll(true);
      await historySettle();
      client.subscribeReply = undefined;
      for (let i = 3; i <= 7; i++) {
        client.epoch++;
        store.invalidateOwnerLiveTailTrust();
        client.page = projectedRows(['1', String(i)]);
        store.resubscribeAll(true);
        await historySettle();
        expect(client.subscriptionCount).assertEqual(i);
        expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,' + String(i));
      }
      old.resolve(historySuccess(projectedRows(['1', '2'])));
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('1,7');
      await store.closeSession('session', 'device');
    });
    it('keeps_open_history_without_background_resubscription_and_recovers_the_missing_turn', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      const pending = new HistoryDeferred();
      client.connectionStatus = 'connecting';
      client.subscribeReply = pending.promise;
      client.page = projectedRows(['2']);
      await store.openSession('device', 'session');
      store.setForeground(false);
      await historySettle();
      expect(client.topics.join(',')).assertEqual('+device/session:session');
      expect(store.isSessionOpen('session', 'device')).assertTrue();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('2');
      client.epoch++;
      store.invalidateOwnerLiveTailTrust();
      client.connectionStatus = 'online';
      store.resubscribeAll(true);
      pending.resolve(historySuccess(true));
      await historySettle();
      expect(client.topics.join(',')).assertEqual('+device/session:session,-device/session:session');
      client.page = projectedRows(['2', '8']);
      store.setForeground(true);
      await historySettle();
      expect(client.topics.join(',')).assertEqual('+device/session:session,-device/session:session,+device/session:session');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('2,8');
      await store.closeSession('session', 'device');
    });
    it('opens_in_background_without_subscribing_and_catches_up_once_on_return', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      store.setForeground(false);
      client.page = projectedRows(['2']);
      await store.openSession('device', 'session');
      await historySettle();
      expect(client.topics.length).assertEqual(0);
      client.page = projectedRows(['2', '8']);
      store.setForeground(true);
      await historySettle();
      expect(client.topics.join(',')).assertEqual('+device/session:session');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('2,8');
      await store.closeSession('session', 'device');
    });
    it('resumes_before_unsubscribe_returns_and_reclaims_the_topic_after_a_late_release', 0, async () => {
      const client = new LifecycleHistoryClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const release = new HistoryDeferred();
      client.releaseReply = release.promise;
      store.setForeground(false);
      await historySettle();
      client.page = projectedRows(['8']);
      store.setForeground(true);
      await historySettle();
      expect(client.topics.join(',')).assertEqual('+device/session:session,-device/session:session,+device/session:session');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('8');
      expect(client.calls.filter((call: DlInvokeOptions) => call.channel === 'maker:session-in-turn').length).assertEqual(2);
      client.page = projectedRows(['8', '9']);
      release.resolve(historySuccess(true));
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('8,9');
      expect(client.topics.join(',')).assertEqual('+device/session:session,-device/session:session,+device/session:session,+device/session:session');
      const failed = new HistoryDeferred();
      client.releaseReply = failed.promise;
      store.setForeground(false);
      await historySettle();
      store.setForeground(true);
      await historySettle();
      const beforeFailure = client.subscriptionCount;
      failed.reject(new Error('timeout'));
      await historySettle();
      expect(client.subscriptionCount).assertEqual(beforeFailure + 1);
      client.releaseReply = undefined;
      await store.closeSession('session', 'device');
    });
    it('reads_the_queue_once_when_the_open_task_starts_running_with_queued_messages', 0, async (): Promise<void> => {
      const client = new RunStartQueueClient();
      const store = new MessageStore();
      const queue = new InputQueueStore();
      store.attach(client);
      queue.attach(client);
      store.onSessionRunStarted = (device: string, session: string): void => queue.refreshQueuedAtRunStart(device, session);
      queue.activateSession('device', 'session');
      await store.openSession('device', 'session');
      await historySettle();
      const running = JSON.parse('{"sessionId":"session","phase":"running"}') as Object;
      const done = JSON.parse('{"sessionId":"session","phase":"completed"}') as Object;
      const token = JSON.parse('{"type":"text_delta","text":"a"}') as Object;
      const rows = JSON.parse('[{"clientId":"q","text":"q","persistedContent":"q","model":"m","workingDir":"/w","createOpts":{},'
        + '"chatMessage":{"role":"user","createdAt":"2026-12-31T00:00:00Z"}}]') as Object;
      const queued: Record<string, Object> = { 'sessionId': 'session', 'pendingQueue': rows };
      const phases = (): string => queue.getBubbles('session', 'device').map((item) => item.phase).join();
      try {
        store.handleSessionActivity(running, 'device');
        await historySettle();
        expect(client.queueReads()).assertEqual(0);
        store.handleSessionActivity(done, 'device');
        client.queue = rows;
        queue.handleProjectionPush(queued, 'device');
        store.handleMakerEvent('session', token, '', 'device');
        store.handleMakerEvent('session', token, '', 'device');
        store.handleSessionActivity(running, 'device');
        await historySettle();
        expect(store.isSessionRunning('session', 'device')).assertTrue();
        expect(client.queueReads()).assertEqual(1);
        expect(phases()).assertEqual('queued');
        store.handleMakerEvent('session', token, '', 'device');
        store.handleSessionActivity(running, 'device');
        await historySettle();
        expect(client.queueReads()).assertEqual(1);
        store.handleSessionActivity(done, 'device');
        client.queue = [];
        store.handleSessionActivity(running, 'device');
        await historySettle();
        expect(client.queueReads()).assertEqual(2);
        expect(phases().includes('queued')).assertFalse();
      } finally {
        queue.clearAll();
        await store.closeSession('session', 'device');
      }
    });
    it('settles the open task from the same complete snapshot without overriding a later turn', 0, async (): Promise<void> => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await historySettle();
      const running = JSON.parse('{"sessionId":"session","phase":"running"}') as Object;
      const done = JSON.parse('{"sessionId":"session","phase":"completed"}') as Object;
      const statuses = new Map<string, boolean>();
      try {
        store.handleSessionActivity(running, 'device');
        expect(store.isSessionRunning('session', 'device')).assertTrue();
        store.captureDeviceActiveSnapshot('device')(statuses, true);
        expect(store.isSessionRunning('session', 'device')).assertFalse();
        const old = store.captureDeviceActiveSnapshot('device');
        store.handleSessionActivity(running, 'device');
        old(statuses, true);
        expect(store.isSessionRunning('session', 'device')).assertTrue();
        const staleRunning = store.captureDeviceActiveSnapshot('device');
        store.handleSessionActivity(done, 'device');
        statuses.set('session', true);
        staleRunning(statuses, true);
        expect(store.isSessionRunning('session', 'device')).assertFalse();
      } finally {
        await store.closeSession('session', 'device');
      }
    });
    it('does_not_follow_latest_after_touch_release_while_reading_older_history', 0, () => {
      expect(canFollowLatest(false, false, false, true)).assertFalse();
    });
    it('does_not_follow_latest_while_touching_or_loading_older_history', 0, () => {
      expect(canFollowLatest(true, true, false, true)).assertFalse();
      expect(canFollowLatest(true, false, true, true)).assertFalse();
      expect(canFollowLatest(true, true, true, true)).assertFalse();
    });
    it('follows_latest_only_when_pinned_idle_and_content_is_present', 0, () => {
      expect(canFollowLatest(true, false, false, true)).assertTrue();
      expect(canFollowLatest(true, false, false, false)).assertFalse();
    });
    it('resolves_deferred_real_anchors_from_subagent_keys_and_tool_use_ids', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = JSON.parse('{"version":1,"items":[{"type":"messages","key":"client-header",'
        + '"messages":[{"id":"db-header","clientId":"client-header","role":"tool_use","toolUseId":"agent-tool",'
        + '"content":{"toolName":"Agent","toolUseId":"agent-tool","input":{"description":"child"}},'
        + '"createdAt":"1970-01-01T00:00:01Z"}],'
        + '"deferred":{"key":"subagent-work","revision":"1","anchorClientId":"client-header","parentToolUseId":"agent-tool",'
        + '"firstMessageId":"a","lastMessageId":"z","startedAtMs":1000,"endedAtMs":2000,"model":"actual-model"}}],"hasMore":false}') as Object;
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const keys: string[] = ['db-header', 'client-header', 'subagent-agent-tool', 'agent-tool'];
      for (const key of keys) {
        const work = store.historyWorkPresentation('device', 'session', key);
        expect(work?.messageId).assertEqual('db-header');
        expect(work?.anchorClientId).assertEqual('client-header');
        expect(work?.parentToolUseId).assertEqual('agent-tool');
      }
      const work = store.historyWorkPresentation('device', 'session', 'subagent-agent-tool');
      await store.loadHistoryDetails('device', 'session', work?.messageId ?? '');
      expect(store.historyWorkPresentation('device', 'session', 'subagent-agent-tool')?.complete).assertTrue();
      expect(store.historyWorkPresentation('device', 'session', 'unrelated')).assertEqual(undefined);
      await store.closeSession('session', 'device');
    });
    it('refreshes_only_the_current_task_without_clearing_messages_or_resubscribing', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historySettle();
      const subscriptions = client.subscriptionCount;
      const started = client.calls.length;
      const pending = new HistoryDeferred();
      client.pageReplies.push(pending.promise);
      const refresh = store.refreshHistoryView('device', 'session', store.historyReadLease('device', 'session'));
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'a')).assertTrue();
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.complete).assertTrue();
      pending.resolve(historySuccess(client.page));
      expect(await refresh).assertTrue();
      expect(client.subscriptionCount).assertEqual(subscriptions);
      expect(client.calls.slice(started).every((call: DlInvokeOptions) => call.channel === 'local-db:messages:view')).assertTrue();
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'a')).assertTrue();
      await store.closeSession('session', 'device');
    });
    it('coalesces_history_invalidations_and_waits_for_one_fresh_trailing_read', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const initial = new HistoryDeferred();
      const tail = new HistoryDeferred();
      client.pageReplies.push(initial.promise, tail.promise);
      const lease = store.historyReadLease('device', 'session');
      const first = store.refreshHistoryView('device', 'session', lease);
      const sameTurn = store.refreshHistoryView('device', 'session', lease);
      expect(first === sameTurn).assertTrue();
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      const invalidated = store.refreshHistoryView('device', 'session', lease);
      const latest = store.refreshHistoryView('device', 'session', lease);
      expect(first === invalidated && first === latest).assertTrue();
      initial.resolve(historySuccess(historyPage(historySummary('stale'))));
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('1');
      tail.resolve(historySuccess(historyPage(historySummary('fresh'))));
      expect(await first).assertTrue();
      expect(await invalidated).assertTrue();
      expect(client.calls.filter((call: DlInvokeOptions) => call.channel === 'local-db:messages:view').length).assertEqual(3);
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('fresh');
      await store.closeSession('session', 'device');
    });
    it('follows_a_new_message_push_without_publishing_the_stale_history_page', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const initial = new HistoryDeferred();
      const tail = new HistoryDeferred();
      client.pageReplies.push(initial.promise, tail.promise);
      const refresh = store.refreshHistoryView('device', 'session', store.historyReadLease('device', 'session'));
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      const created: Record<string, Object> = {};
      created['sessionId'] = 'session';
      created['message'] = historyRow('pushed', 'new push');
      store.handleSessionPush('device', 'local-db:messages:created', created);
      initial.resolve(historySuccess(historyPageWithMessages(historySummary('stale'), [historyRow('pushed', 'stale body')])));
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('1');
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'pushed')?.content).assertEqual('new push');
      tail.resolve(historySuccess(historyPageWithMessages(historySummary('fresh'), [historyRow('pushed', 'new push')])));
      expect(await refresh).assertTrue();
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('fresh');
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'pushed')?.content).assertEqual('new push');
      await store.closeSession('session', 'device');
    });
    it('refreshes_after_an_inherited_projection_read_instead_of_treating_it_as_fresh', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const inherited = new HistoryDeferred();
      const tail = new HistoryDeferred();
      client.pageReplies.push(inherited.promise, tail.promise);
      const healing = store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      const refresh = store.refreshHistoryView('device', 'session', store.historyReadLease('device', 'session'));
      await historySettle();
      expect(client.calls.filter((call: DlInvokeOptions) => call.channel === 'local-db:messages:view').length).assertEqual(2);
      inherited.resolve(historySuccess(historyPage(historySummary('inherited'))));
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      tail.resolve(historySuccess(historyPage(historySummary('fresh'))));
      await healing;
      expect(await refresh).assertTrue();
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('fresh');
      await store.closeSession('session', 'device');
    });
    it('rejects_retired_refresh_leases_without_requests_and_drops_inflight_results', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await historySettle();
      const lease = store.historyReadLease('device', 'session');
      const started = client.calls.length;
      expect(await store.refreshHistoryView('other-device', 'session', lease)).assertFalse();
      expect(await store.refreshHistoryView('device', 'session', '')).assertFalse();
      expect(client.calls.length).assertEqual(started);
      const pending = new HistoryDeferred();
      client.pageReplies.push(pending.promise);
      const refresh = store.refreshHistoryView('device', 'session', lease);
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      client.epoch += 1;
      pending.resolve(historySuccess(historyPage(historySummary('retired'))));
      expect(await refresh).assertFalse();
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('1');
      const after = client.calls.length;
      expect(await store.refreshHistoryView('device', 'session', lease)).assertFalse();
      expect(client.calls.length).assertEqual(after);
      await store.closeSession('session', 'device');
    });
    it('keeps_history_on_refresh_failure_and_allows_the_next_request_to_retry', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const lease = store.historyReadLease('device', 'session');
      client.pageReplies.push(Promise.resolve(historySuccess(JSON.parse('{"version":2,"items":[]}') as Object)));
      expect(await store.refreshHistoryView('device', 'session', lease)).assertFalse();
      expect(store.getMessages('session', 'device')[0].id).assertEqual('history-work:work');
      client.page = historyPage(historySummary('retry'));
      expect(await store.refreshHistoryView('device', 'session', lease)).assertTrue();
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('retry');
      await store.closeSession('session', 'device');
    });
    // Unit: a subscription ACK can arrive after the latest history reply on the same recovered link.
    it('shows_recovered_history_without_waiting_for_subscription_ack', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      client.page = projectedRows(['2']);
      await store.openSession('device', 'session');
      const ack = new HistoryDeferred();
      client.subscribeReply = ack.promise;
      client.page = projectedRows(['8']);
      const recovery = store.resubscribeAndHeal('device', 'session');
      await historySettle();
      const displayedBeforeAck = messageIds(store.getMessages('session', 'device'));
      ack.resolve(historySuccess(true));
      await recovery;
      expect(displayedBeforeAck).assertEqual('8');
      await store.closeSession('session', 'device');
    });
    // #15808 / unit, same task: latest page [8] is visible while its gap page waits.
    // Only the exact prior boundary [3] can reattach [2] and replace the offline window.
    it('publishes_latest_before_bridging_and_persists_only_after_the_join', 0, async () => {
      const client = new HistoryMockDlClient();
      const cache = new HistoryRecordingCache();
      const store = new MessageStore(cache);
      store.attach(client);
      client.page = projectedRows(['2', '3'], '2');
      await store.openSession('device', 'session');
      const older = new HistoryDeferred();
      client.pageReplies.push(Promise.resolve(historySuccess(projectedRows(['8'], '8'))), older.promise);
      await store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('8');
      expect(messageIds(cache.messages)).assertEqual('2,3');
      const paging = store.loadOlder('device', 'session');
      older.resolve(historySuccess(projectedRows(['3', '4'], '3')));
      await paging;
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('2,3,4,8');
      expect(messageIds(cache.messages)).assertEqual('2,3,4,8');
      expect(client.calls.filter((call: DlInvokeOptions) => call.channel === 'local-db:messages:view').length).assertEqual(3);
      await store.closeSession('session', 'device');
    });
    // #15808 / unit, five disjoint pages cannot reuse [2,3] or write over it on leave.
    it('limits_automatic_gap_pages_and_does_not_cache_disconnected_ranges', 0, async () => {
      const client = new HistoryMockDlClient();
      const cache = new HistoryRecordingCache();
      const store = new MessageStore(cache);
      store.attach(client);
      client.page = projectedRows(['2', '3'], '2');
      await store.openSession('device', 'session');
      for (let id = 10; id >= 5; id--) {
        client.pageReplies.push(Promise.resolve(historySuccess(projectedRows([String(id)], String(id)))));
      }
      await store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 6);
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('6,7,8,9,10');
      expect(client.pageReplies.length).assertEqual(1);
      await store.closeSession('session', 'device');
      expect(messageIds(cache.messages)).assertEqual('2,3');
    });
    // #15808 / unit, failure of the first bridge page still leaves [8] readable and [2,3] restorable offline.
    it('keeps_latest_visible_and_the_prior_cache_after_bridge_failure', 0, async () => {
      const client = new HistoryMockDlClient();
      const cache = new HistoryRecordingCache();
      const store = new MessageStore(cache);
      store.attach(client);
      client.page = projectedRows(['2', '3'], '2');
      await store.openSession('device', 'session');
      const older = new HistoryDeferred();
      client.pageReplies.push(Promise.resolve(historySuccess(projectedRows(['8'], '8'))), older.promise);
      await store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      older.resolve(historySuccess(JSON.parse('{"version":2,"items":[]}') as Object));
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('8');
      await store.closeSession('session', 'device');
      expect(messageIds(cache.messages)).assertEqual('2,3');
    });
    // #15808 / unit: the missing bridge hid row 2 when Desktop deleted it.
    // A later exact anchor at 3 must not restore row 2 from the retained prefix.
    it('does_not_restore_a_message_deleted_from_the_retained_history', 0, async () => {
      const client = new HistoryMockDlClient();
      const cache = new HistoryRecordingCache();
      const store = new MessageStore(cache);
      store.attach(client);
      client.page = projectedRows(['2', '3'], '2');
      await store.openSession('device', 'session');
      const older = new HistoryDeferred();
      client.pageReplies.push(Promise.resolve(historySuccess(projectedRows(['8'], '8'))), older.promise);
      await store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 3);
      client.page = projectedRows(['3', '4', '8'], '3');
      const deleted: Record<string, Object> = {};
      deleted['sessionId'] = 'session';
      deleted['clientId'] = '2';
      store.handleSessionPush('device', 'local-db:messages:deleted', deleted);
      older.resolve(historySuccess(projectedRows(['3', '4'], '3')));
      await historyWaitForCalls(client, 'local-db:messages:view', 4);
      await historySettle();
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('3,4,8');
      expect(messageIds(cache.messages)).assertEqual('3,4,8');
      await store.closeSession('session', 'device');
    });
    // #15808 / unit: the old Host sends a new tail after reconnect but has no view capability.
    it('uses_raw_history_without_projected_backfill_on_legacy_reconnect', 0, async () => {
      const client = new HistoryMockDlClient();
      client.supported = false;
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const newest = historyRow('legacy-reconnected');
      newest.createdAt = '1970-01-01T00:00:02Z';
      client.rawPage = [newest];
      await store.resubscribeAndHeal('device', 'session');
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('legacy-reconnected');
      expect(client.calls.filter((call: DlInvokeOptions) => call.channel === 'local-db:messages:list').length).assertEqual(2);
      expect(client.calls.some((call: DlInvokeOptions) => call.channel === 'local-db:messages:view')).assertFalse();
      await store.closeSession('session', 'device');
    });
    it('formats_host_activity_lines_without_reinterpreting_truncated_inputs', 0, () => {
      const text = (key: string, args: string[]): string => key + ':' + args.join('|');
      const thinking = JSON.parse('{"kind":"thinking","text":"host thought"}') as Record<string, Object>;
      expect(formatHistoryWorkLine(thinking, text)).assertEqual('host thought');
      const command = JSON.parse('{"kind":"tool","toolName":"Bash","input":{"command":"cat harmless"},'
        + '"descriptor":{"kind":"command","command":"git push origin main","intent":{"action":"gitPush","target":"origin"}}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(command, text)).assertEqual('v132_history_action_run_command:');
      const description = JSON.parse('{"kind":"tool","toolName":"Bash","descriptor":{"kind":"command",'
        + '"description":"host description","command":"cat ignored","intent":{"action":"read","target":"ignored"}}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(description, text)).assertEqual('host description');
      const intent = JSON.parse('{"kind":"tool","toolName":"exec","descriptor":{"kind":"command",'
        + '"command":"truncated…","intent":{"action":"search","target":"actual host target"}}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(intent, text)).assertEqual('v132_history_action_search:actual host target');
    });
    it('formats_descriptor_file_operations_and_preserves_shell_entry_counts', 0, () => {
      const text = (key: string, args: string[]): string => key + ':' + args.join('|');
      const file = JSON.parse('{"kind":"tool","toolName":"Read","descriptor":{"kind":"file","action":"read",'
        + '"filePath":"/private/path","fileName":"host-name.ets"}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(file, text)).assertEqual('v132_history_action_read:host-name.ets');
      const rename = JSON.parse('{"kind":"tool","toolName":"file_change","descriptor":{"kind":"fileChange",'
        + '"changes":[{"action":"move","fileName":"old.ets","moveFileName":"new.ets"}]}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(rename, text)).assertEqual('v132_history_action_rename:old.ets → new.ets');
      const multiple = JSON.parse('{"kind":"tool","toolName":"file_change","descriptor":{"kind":"fileChange",'
        + '"changes":[{"action":"update","fileName":"one.ets"},{},{}]}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(multiple, text)).assertEqual('v132_history_updated_files:3');
    });
    it('formats_web_search_and_service_labels_from_projected_fields', 0, () => {
      const text = (key: string, args: string[]): string => key + ':' + args.join('|');
      const descriptors: Record<string, Object>[] = [
        JSON.parse('{"kind":"web","mode":"fetch","target":"https://example.test"}') as Record<string, Object>,
        JSON.parse('{"kind":"search","mode":"grep","pattern":"host pattern"}') as Record<string, Object>,
        JSON.parse('{"kind":"todo"}') as Record<string, Object>,
        JSON.parse('{"kind":"task","description":"host subagent description"}') as Record<string, Object>,
        JSON.parse('{"kind":"mcp","serverLabel":"Host Server","toolLabel":"Host Tool"}') as Record<string, Object>,
        JSON.parse('{"kind":"dynamic","namespace":"Host Namespace","toolLabel":"Host Tool"}') as Record<string, Object>,
        JSON.parse('{"kind":"collab","toolLabel":"Host Collaborator"}') as Record<string, Object>,
        JSON.parse('{"kind":"generic","toolName":"Host Generic"}') as Record<string, Object>,
      ];
      const expected: string[] = ['v132_history_action_fetch:https://example.test', 'v132_history_action_search:host pattern',
        'v132_history_action_update_todos:', 'host subagent description', 'v132_history_action_use:Host Server · Host Tool',
        'v132_history_action_use:Host Namespace · Host Tool', 'v132_history_action_use:Host Collaborator', 'v132_history_action_use:Host Generic'];
      for (let index = 0; index < descriptors.length; index++) {
        const line: Record<string, Object> = {};
        line['kind'] = 'tool';
        line['toolName'] = 'fallback';
        line['descriptor'] = descriptors[index];
        expect(formatHistoryWorkLine(line, text)).assertEqual(expected[index]);
      }
    });
    it('falls_back_for_missing_descriptors_and_missing_translations', 0, () => {
      const text = (_key: string, _args: string[]): string => '';
      const missing = JSON.parse('{"kind":"tool","toolName":"legacy tool"}') as Record<string, Object>;
      expect(formatHistoryWorkLine(missing, text)).assertEqual('legacy tool');
      const file = JSON.parse('{"kind":"tool","toolName":"Read","descriptor":{"kind":"file","action":"read","fileName":"host.ets"}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(file, text)).assertEqual('Read');
      const malformed = JSON.parse('{"kind":"tool","toolName":"file_change","descriptor":{"kind":"fileChange","changes":[]}}') as Record<string, Object>;
      expect(formatHistoryWorkLine(malformed, text)).assertEqual('file_change');
    });
    it('requests_lazy_details_and_work_lines_without_increasing_budgets', 0, async () => {
      const client = new HistoryMockDlClient();
      const adapter = new HistoryViewAdapter();
      adapter.available(client, 'device', 'session');
      await adapter.page(client, 'device', 'session', false, 'lease', () => true);
      const options = client.calls[0].args[1] as Record<string, Object>;
      expect(options['lazyDetails']).assertTrue();
      expect(options['workLines']).assertTrue();
      expect(Object.keys(options).length).assertEqual(2);
      expect(client.calls.some((call: DlInvokeOptions) => call.channel === 'local-db:messages:work-details')).assertFalse();
    });
    it('accepts_missing_optional_fields_from_old_hosts', 0, () => {
      const summary = JSON.parse('{"key":"work","revision":"1","firstMessageId":"a","lastMessageId":"z",'
        + '"startedAtMs":1000,"endedAtMs":2000}') as Record<string, Object>;
      const message = parseHistoryProjection(historyPage(summary), 'session').messages[0];
      const presentation = projectHistoryWorkPresentation(message, 'idle', false, []);
      expect(presentation.lines.length).assertEqual(0);
      expect(presentation.artifacts.length).assertEqual(0);
      expect(presentation.model).assertEqual('');
      expect(presentation.awaitingDetails).assertTrue();
    });
    it('displays_legacy_summaries_without_detail_range_endpoints', 0, () => {
      const summary = JSON.parse('{"key":"work","revision":"1"}') as Record<string, Object>;
      const message = parseHistoryProjection(historyPage(summary), 'session').messages[0];
      const presentation = projectHistoryWorkPresentation(message, 'idle', false, []);
      expect(message.id).assertEqual('history-work:work');
      expect(message.role).assertEqual('thinking');
      expect(presentation.key).assertEqual('work');
      expect(presentation.revision).assertEqual('1');
      expect(readStr(presentation.summary, 'firstMessageId')).assertEqual('');
      expect(readStr(presentation.summary, 'lastMessageId')).assertEqual('');
      expect(hasHistoryWorkReference(summary)).assertFalse();
      expect(historyDetailWindow(summary, [historyRow('a')]).length).assertEqual(0);
    });
    it('reads_legacy_nested_wrappers_and_deferred_outlines_without_full_references', 0, () => {
      const raw = JSON.parse('{"version":1,"items":[{"type":"work","children":['
        + '{"type":"messages","key":"header","messages":[{"id":"header","clientId":"header",'
        + '"role":"assistant","content":"visible prose","createdAt":"1970-01-01T00:00:01Z"}],'
        + '"deferred":{"key":"subagent","revision":"1","anchorClientId":"header","model":"actual-model"}},'
        + '{"type":"work","summary":{"key":"work","revision":"1"}}]}],"hasMore":false}') as Object;
      const page = parseHistoryProjection(raw, 'session');
      expect(page.messages.length).assertEqual(2);
      expect(page.messages[0].content).assertEqual('visible prose');
      expect(page.messages[1].id).assertEqual('history-work:work');
      expect(readBool(page.messages[0].agentMeta, 'historyWorkDeferred', false)).assertTrue();
      const deferred = projectHistoryWorkPresentation(page.messages[0], 'idle', false, []);
      expect(deferred.key).assertEqual('subagent');
      expect(deferred.model).assertEqual('actual-model');
      expect(hasHistoryWorkReference(deferred.summary)).assertFalse();
    });
    it('requires_complete_current_and_incoming_references_for_work_patches', 0, () => {
      const summary = JSON.parse('{"key":"work","revision":"1"}') as Record<string, Object>;
      const legacy = parseHistoryProjection(historyPage(summary), 'session').messages[0];
      const complete = parseHistoryProjection(historyPage(historySummary()), 'session').messages[0];
      const incomplete = JSON.parse('{"key":"work","revision":"2","firstMessageId":"a"}') as Record<string, Object>;
      expect(canApplyHistoryWorkPatch(legacy, historyPatch(historySummary('2')))).assertFalse();
      expect(canApplyHistoryWorkPatch(complete, historyPatch(incomplete))).assertFalse();
      expect(canApplyHistoryWorkPatch(complete, historyPatch(historySummary('2')))).assertTrue();
    });
    it('rejects_incomplete_detail_and_intent_references_before_any_remote_request', 0, async () => {
      const client = new HistoryMockDlClient();
      const adapter = new HistoryViewAdapter();
      const incomplete: Record<string, Object>[] = [
        JSON.parse('{"key":"work","revision":"1"}') as Record<string, Object>,
        JSON.parse('{"key":"work","revision":"1","firstMessageId":"a"}') as Record<string, Object>,
        JSON.parse('{"key":"work","revision":"1","lastMessageId":"z"}') as Record<string, Object>,
      ];
      for (const summary of incomplete) {
        let detailRejected = false;
        let intentRejected = false;
        try {
          await adapter.details(client, 'device', 'session', summary, () => true, (_rows: RemoteMessage[]): void => {});
        } catch (error) { detailRejected = error instanceof Error; }
        try { await adapter.retain(client, 'device', 'session', summary, () => true); }
        catch (error) { intentRejected = error instanceof Error; }
        expect(detailRejected).assertTrue();
        expect(intentRejected).assertTrue();
      }
      expect(client.calls.length).assertEqual(0);
      const completeLegacy = JSON.parse('{"key":"work","firstMessageId":"a","lastMessageId":"z"}') as Record<string, Object>;
      expect(hasHistoryWorkReference(completeLegacy)).assertTrue();
      let received = 0;
      await adapter.details(client, 'device', 'session', completeLegacy, () => true,
        (rows: RemoteMessage[]): void => { received += rows.length; });
      expect(received).assertEqual(2);
    });
    it('keeps_loaded_history_when_the_desktop_app_closes_and_returns_over_the_same_handshake', 0, async () => {
      const harness = new LinkHarness();
      const host = new HistoryHost(await harness.online());
      const cache = new HistoryRecordingCache();
      const store = new MessageStore(cache);
      store.attach(harness.client);
      await host.open(harness.client);
      host.pages = [projectedRows(['100', '101'], '100'), projectedRows(['5', '6'], '5')];
      await host.serve(store.openSession('device', 'session'));
      await host.serve(store.loadOlder('device', 'session'));
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('5,6,100,101');

      host.capabilities = [];
      host.appOpen = false;
      await host.open(harness.client);
      await host.serve(store.resubscribeAndHeal('device', 'session'));
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('5,6,100,101');
      expect(messageIds(cache.messages)).assertEqual('5,6,100,101');

      host.appOpen = true;
      host.channels = [];
      host.pages = [projectedRows(['100', '101', '102'], '100')];
      host.rows = [historyRow('raw')];
      await host.serve(store.resubscribeAndHeal('device', 'session'));
      expect(messageIds(store.getMessages('session', 'device'))).assertEqual('5,6,100,101,102');
      expect(messageIds(cache.messages)).assertEqual('5,6,100,101,102');
      expect(host.channels.includes('local-db:messages:list')).assertFalse();
      await host.serve(store.closeSession('session', 'device'));
      harness.client.stop();
    });
    it('reads_raw_history_without_asking_hosts_that_predate_the_view_and_after_a_refusal', 0, async () => {
      const read = async (capabilities: string[] | undefined): Promise<string> => {
        const harness = new LinkHarness();
        const host = new HistoryHost(await harness.online());
        host.capabilities = capabilities;
        host.viewAllowed = false;
        host.rows = [historyRow('raw')];
        const store = new MessageStore();
        store.attach(harness.client);
        await host.open(harness.client);
        await host.serve(store.openSession('device', 'session'));
        expect(messageIds(store.getMessages('session', 'device'))).assertEqual('raw');
        harness.client.stop();
        return host.channels.filter((channel: string): boolean => channel.startsWith('local-db:messages:'))
          .map((channel: string): string => channel.slice('local-db:messages:'.length)).join(',');
      };
      expect(await read(undefined)).assertEqual('list');
      expect(await read(['reliable-transport-v1'])).assertEqual('list');
      expect(await read([])).assertEqual('view,list');
      expect(await read(['transport-ack-v2'])).assertEqual('view,list');
    });
    it('falls_back_to_raw_history_for_unadvertised_and_rejected_views', 0, async () => {
      for (const advertised of [false, true]) {
        const client = new HistoryMockDlClient();
        client.supported = advertised;
        client.rejectView = advertised;
        const store = new MessageStore();
        store.attach(client);
        expect(await store.openSession('device', 'session')).assertTrue();
        expect(store.getMessages('session', 'device')[0].id).assertEqual('legacy');
        expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), store.historyReadLease('device', 'session'))).assertFalse();
        await store.closeSession('session', 'device');
      }
    });
    it('reads_details_when_an_old_host_rejects_advisory_intent', 0, async () => {
      const client = new HistoryMockDlClient();
      client.rejectIntent = true;
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'history-work:work');
      expect(store.historyDetailState('device', 'session', 'history-work:work')).assertEqual('complete');
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'a')).assertTrue();
      await store.closeSession('session', 'device');
    });
    it('retains_lines_and_artifacts_when_old_host_details_are_unavailable', 0, async () => {
      const client = new HistoryMockDlClient();
      client.rejectDetails = true;
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'history-work:work');
      const presentation = store.historyWorkPresentation('device', 'session', 'history-work:work');
      expect(presentation?.failed).assertTrue();
      expect(presentation?.lines.length).assertEqual(2);
      expect(presentation?.artifacts.length).assertEqual(1);
      await store.closeSession('session', 'device');
    });
    it('keeps_activity_lines_visible_while_expanded_details_are_pending', 0, async () => {
      const client = new HistoryMockDlClient();
      const pending = new HistoryDeferred();
      client.detailReplies.push(pending.promise);
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const loading = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
      const presentation = store.historyWorkPresentation('device', 'session', 'history-work:work');
      expect(presentation?.loading).assertTrue();
      expect(presentation?.expanded).assertTrue();
      expect(presentation?.awaitingDetails).assertTrue();
      expect(presentation?.lines.length).assertEqual(2);
      pending.resolve(historySuccess(historyDetails([historyRow('a'), historyRow('z')])));
      await loading;
      const completed = store.historyWorkPresentation('device', 'session', 'history-work:work');
      expect(completed?.awaitingDetails).assertFalse();
      expect(completed?.artifacts.length).assertEqual(1);
      expect(completed?.model).assertEqual('actual-child-model');
      await store.closeSession('session', 'device');
    });
    it('applies_only_matching_base_revisions_and_preserves_terminal_projection', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const lease = store.historyReadLease('device', 'session');
      const terminal = historySummary('2');
      terminal['isStreaming'] = false;
      terminal['lines'] = [];
      expect(store.handleHistoryWorkPatch('device', historyPatch(terminal), lease)).assertTrue();
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('3')), lease)).assertFalse();
      const presentation = store.historyWorkPresentation('device', 'session', 'history-work:work');
      expect(presentation?.revision).assertEqual('2');
      expect(readBool(presentation?.summary ?? {}, 'isStreaming', true)).assertFalse();
      expect(presentation?.artifacts.length).assertEqual(1);
      await store.closeSession('session', 'device');
    });
    it('rejects_range_start_and_parent_scope_changes_even_with_matching_revision', 0, () => {
      const message = parseHistoryProjection(historyPage(historySummary()), 'session').messages[0];
      expect(canApplyHistoryWorkPatch(message, historyPatch(historySummary('2', 'changed')))).assertFalse();
      const nested = historySummary('2');
      nested['parentToolUseId'] = 'other-parent';
      expect(canApplyHistoryWorkPatch(message, historyPatch(nested))).assertFalse();
      expect(canApplyHistoryWorkPatch(message, historyPatch(historySummary('2', 'a', 'new-tail')))).assertTrue();
    });
    it('retains_nested_summaries_and_deferred_subagent_ownership', 0, () => {
      const leaf = historyItem(historySummary());
      const nested = historySummary();
      nested['key'] = 'subagent';
      nested['parentToolUseId'] = 'agent-tool';
      nested['anchorClientId'] = 'agent-header';
      const header = historyRow('agent-header');
      header.role = 'tool_use';
      const source: Record<string, Object> = {};
      const headers: RemoteMessage[] = [header];
      source['type'] = 'messages';
      source['key'] = 'agent-header';
      source['messages'] = headers;
      source['deferred'] = nested;
      const outer = historyItem(historySummary());
      const children: Object[] = [leaf, source];
      outer['children'] = children;
      const root: Record<string, Object> = {};
      const items: Object[] = [outer];
      root['version'] = 1;
      root['items'] = items;
      const messages = parseHistoryProjection(root, 'session').messages;
      expect(messages.length).assertEqual(2);
      expect(Array.isArray(messages[0].agentMeta['historyWorkParents'])).assertTrue();
      expect(canApplyHistoryWorkPatch(messages[0], historyPatch(historySummary('2')))).assertFalse();
      expect(readBool(messages[1].agentMeta, 'historyWorkDeferred', false)).assertTrue();
      const presentation = projectHistoryWorkPresentation(messages[1], 'loading', true, []);
      expect(presentation.parentToolUseId).assertEqual('agent-tool');
      expect(presentation.model).assertEqual('actual-child-model');
      expect(presentation.artifacts.length).assertEqual(1);
    });
    it('reads_deferred_subagent_details_by_the_real_anchor_row', 0, async () => {
      const client = new HistoryMockDlClient();
      client.page = JSON.parse('{"version":1,"items":[{"type":"messages","key":"agent-header",'
        + '"messages":[{"id":"agent-header","clientId":"agent-header","role":"tool_use","content":"Agent","createdAt":"1970-01-01T00:00:01Z"}],'
        + '"deferred":{"key":"subagent","revision":"1","anchorClientId":"agent-header","parentToolUseId":"agent-tool",'
        + '"firstMessageId":"a","lastMessageId":"z","startedAtMs":1000,"endedAtMs":2000,"model":"actual-model"}}],"hasMore":false}') as Object;
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'agent-header');
      const call = client.calls.find((candidate: DlInvokeOptions) => candidate.channel === 'local-db:messages:work-details');
      expect(readStr(call?.args[1] as Record<string, Object>, 'parentToolUseId')).assertEqual('agent-tool');
      expect(store.historyWorkPresentation('device', 'session', 'agent-header')?.complete).assertTrue();
      store.hideHistoryDetails('device', 'session', 'agent-header');
      await store.closeSession('session', 'device');
    });
    it('invalidates_reference_identity_for_same_revision_range_replacement', 0, () => {
      const previous = historySummary();
      const replacement = historySummary('1', 'a', 'new-tail');
      expect(historyWorkReferenceIdentity(previous) === historyWorkReferenceIdentity(replacement)).assertFalse();
      const body = [historyRow('a'), historyRow('middle'), historyRow('z')];
      expect(historyDetailWindow(historySummary('2', 'middle', 'z'), body).length).assertEqual(2);
      expect(historyDetailWindow(historySummary('2', 'absent', 'z'), body).length).assertEqual(0);
    });
    it('rejects_old_detail_reads_after_work_revision_changes', 0, async () => {
      const client = new HistoryMockDlClient();
      const oldRead = new HistoryDeferred();
      const freshRead = new HistoryDeferred();
      client.detailReplies.push(oldRead.promise, freshRead.promise);
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const loading = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), store.historyReadLease('device', 'session'))).assertTrue();
      await historyWaitForCalls(client, 'local-db:messages:work-details', 2);
      freshRead.resolve(historySuccess(historyDetails([historyRow('a', 'fresh'), historyRow('z', 'fresh')])));
      await historySettle();
      oldRead.resolve(historySuccess(historyDetails([historyRow('a', 'stale'), historyRow('z', 'stale')])));
      await loading;
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'a')?.content).assertEqual('fresh');
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('2');
      await store.closeSession('session', 'device');
    });
    it('rejects_old_detail_reads_after_same_revision_range_replacement', 0, async () => {
      const client = new HistoryMockDlClient();
      const oldRead = new HistoryDeferred();
      client.detailReplies.push(oldRead.promise);
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const loading = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
      client.page = historyPage(historySummary('1', 'new-first', 'new-last'));
      client.detailReplies.push(Promise.resolve(historySuccess(historyDetails([historyRow('new-first'), historyRow('new-last')]))));
      await store.resubscribeAndHeal('device', 'session');
      await historySettle();
      oldRead.resolve(historySuccess(historyDetails([historyRow('a', 'stale'), historyRow('z', 'stale')])));
      await loading;
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'a')).assertFalse();
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'new-first')).assertTrue();
      await store.closeSession('session', 'device');
    });
    it('preserves_completed_details_and_new_artifacts_at_the_same_revision', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'history-work:work');
      const summary = historySummary();
      summary['artifacts'] = JSON.parse('[{"path":"/work/new-output.txt","source":"command","createdAt":"1970-01-01T00:00:02Z","exclude":"command"}]') as Object[];
      client.page = historyPage(summary);
      await store.resubscribeAndHeal('device', 'session');
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.complete).assertTrue();
      const artifacts = store.historyWorkPresentation('device', 'session', 'history-work:work')?.artifacts ?? [];
      expect(readStr(artifacts[0], 'path')).assertEqual('/work/new-output.txt');
      expect(readStr(artifacts[0], 'exclude')).assertEqual('command');
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'a')).assertTrue();
      await store.closeSession('session', 'device');
    });
    it('keeps_the_previous_detail_window_until_all_replacement_pages_settle', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      await store.loadHistoryDetails('device', 'session', 'history-work:work');
      const tail = new HistoryDeferred();
      client.detailReplies.push(Promise.resolve(historySuccess(historyDetails([historyRow('a', 'new')], 'cursor'))), tail.promise);
      const terminal = historySummary('2');
      terminal['isStreaming'] = false;
      expect(store.handleHistoryWorkPatch('device', historyPatch(terminal), store.historyReadLease('device', 'session'))).assertTrue();
      await historyWaitForCalls(client, 'local-db:messages:work-details', 3);
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'a')?.content).assertEqual('detail');
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'z')).assertTrue();
      tail.resolve(historySuccess(historyDetails([historyRow('z', 'new')])));
      await historySettle();
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'a')?.content).assertEqual('new');
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.artifacts.length).assertEqual(1);
      await store.closeSession('session', 'device');
    });
    it('rejects_patches_while_a_page_read_is_in_flight', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const pending = new HistoryDeferred();
      client.pageReplies.push(pending.promise);
      const healing = store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), store.historyReadLease('device', 'session'))).assertFalse();
      pending.resolve(historySuccess(client.page));
      await healing;
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('1');
      await store.closeSession('session', 'device');
    });
    it('drops_late_pages_after_the_session_lease_is_replaced', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const pending = new HistoryDeferred();
      client.pageReplies.push(pending.promise);
      const healing = store.resubscribeAndHeal('device', 'session');
      await historyWaitForCalls(client, 'local-db:messages:view', 2);
      await store.closeSession('session', 'device');
      client.page = historyPage(historySummary('fresh'));
      await store.openSession('device', 'session');
      pending.resolve(historySuccess(historyPage(historySummary('stale'))));
      await healing;
      expect(store.historyWorkPresentation('device', 'session', 'history-work:work')?.revision).assertEqual('fresh');
      await store.closeSession('session', 'device');
    });
    it('keeps_new_created_content_when_a_detail_read_finishes_late', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const pending = new HistoryDeferred();
      client.detailReplies.push(pending.promise);
      const loading = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
      const created: Record<string, Object> = {};
      created['sessionId'] = 'session';
      created['message'] = historyRow('a', 'pushed');
      store.handleSessionPush('device', 'local-db:messages:created', created);
      pending.resolve(historySuccess(historyDetails([historyRow('a', 'stale'), historyRow('z')])));
      await loading;
      expect(store.getMessages('session', 'device').find((row: RemoteMessage) => row.id === 'a')?.content).assertEqual('pushed');
      await store.closeSession('session', 'device');
    });
    it('rejects_retired_connection_account_device_and_session_leases', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      store.setCacheAccountScope('account-a');
      await store.openSession('device', 'session');
      const originalLease = store.historyReadLease('device', 'session');
      client.epoch += 1;
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), originalLease)).assertFalse();
      await store.resubscribeAndHeal('device', 'session');
      const connectedLease = store.historyReadLease('device', 'session');
      store.setCacheAccountScope('account-b');
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), connectedLease)).assertFalse();
      await store.resubscribeAndHeal('device', 'session');
      const accountLease = store.historyReadLease('device', 'session');
      expect(store.handleHistoryWorkPatch('other-device', historyPatch(historySummary('2')), accountLease)).assertFalse();
      await store.closeSession('session', 'device');
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), accountLease)).assertFalse();
      await store.openSession('device', 'session');
      expect(store.handleHistoryWorkPatch('device', historyPatch(historySummary('2')), accountLease)).assertFalse();
      await store.closeSession('session', 'device');
    });
    it('drops_pending_details_after_connection_and_account_changes', 0, async () => {
      for (const changeAccount of [false, true]) {
        const client = new HistoryMockDlClient();
        const store = new MessageStore();
        store.attach(client);
        store.setCacheAccountScope('account-a');
        await store.openSession('device', 'session');
        const pending = new HistoryDeferred();
        client.detailReplies.push(pending.promise);
        const loading = store.loadHistoryDetails('device', 'session', 'history-work:work');
        await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
        if (changeAccount) store.setCacheAccountScope('account-b');
        else client.epoch += 1;
        pending.resolve(historySuccess(historyDetails([historyRow('stale')])));
        await loading;
        expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'stale')).assertFalse();
        await store.closeSession('session', 'device');
      }
    });
    it('does_not_resurrect_a_cancelled_detail_read_after_reexpansion', 0, async () => {
      const client = new HistoryMockDlClient();
      const store = new MessageStore();
      store.attach(client);
      await store.openSession('device', 'session');
      const retired = new HistoryDeferred();
      const current = new HistoryDeferred();
      client.detailReplies.push(retired.promise, current.promise);
      const firstRead = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 1);
      store.hideHistoryDetails('device', 'session', 'history-work:work');
      const secondRead = store.loadHistoryDetails('device', 'session', 'history-work:work');
      await historyWaitForCalls(client, 'local-db:messages:work-details', 2);
      retired.resolve(historySuccess(historyDetails([historyRow('retired')])));
      await firstRead;
      expect(store.historyDetailState('device', 'session', 'history-work:work')).assertEqual('loading');
      current.resolve(historySuccess(historyDetails([historyRow('a', 'current'), historyRow('z')])));
      await secondRead;
      expect(store.getMessages('session', 'device').some((row: RemoteMessage) => row.id === 'retired')).assertFalse();
      expect(store.historyDetailState('device', 'session', 'history-work:work')).assertEqual('complete');
      await store.closeSession('session', 'device');
    });
  });
}
