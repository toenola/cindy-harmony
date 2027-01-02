import { COMPANION_THREAD_LIST, CompanionThread, companionThreadRequest, companionThreads, companionThreadSession,
  companionThreadsUnsupported } from './CompanionThreads';
import { RemoteSession } from './TaskModels';

export type CompanionTopicState = 'loaded' | 'failed';

export class CompanionTopicTarget {
  key: string = '';
  deviceId: string = '';
  botId: string = '';
  rootSessionId: string = '';
  refreshKey: string = '';
  limit: number = 0;
}

export class CompanionTopicSession {
  stamp: string = '';
  session?: RemoteSession;
  failed: boolean = false;
}

export class CompanionTopics {
  refreshKey: string = '';
  state: CompanionTopicState = 'loaded';
  threads: CompanionThread[] = [];
  sessions: Map<string, CompanionTopicSession> = new Map();

  rows(): CompanionThread[] {
    return this.threads.filter((thread: CompanionThread): boolean => {
      const item = this.sessions.get(thread.sessionId);
      return !item || item.failed || item.session !== undefined;
    });
  }
}

type CompanionTopicInvoke = (device: string, channel: string, args: Object[], current: () => boolean) => Promise<Object | undefined>;

function topicStamp(thread: CompanionThread): string {
  return thread.at + ':' + thread.unreadCount;
}

export class CompanionTopicReader {
  private targets: Map<string, CompanionTopicTarget> = new Map();
  private records: Map<string, CompanionTopics> = new Map();
  private generation: number = 0;
  private reading: boolean = false;
  private readonly invoke: CompanionTopicInvoke;
  private readonly changed: () => void;

  constructor(invoke: CompanionTopicInvoke, changed: () => void) {
    this.invoke = invoke;
    this.changed = changed;
  }

  topics(key: string): CompanionTopics | undefined {
    return this.records.get(key);
  }

  want(target: CompanionTopicTarget): void {
    this.targets.set(target.key, target);
    void this.drain();
  }

  drop(key: string): void {
    this.targets.delete(key);
    this.forgetFailures(key);
  }

  retry(key: string): void {
    this.forgetFailures(key);
    void this.drain();
  }

  refresh(): void {
    this.records.forEach((topics: CompanionTopics): void => {
      topics.refreshKey = '';
      topics.sessions.forEach((item: CompanionTopicSession): void => { item.stamp = ''; });
    });
    void this.drain();
  }

  clear(): void {
    this.generation += 1;
    this.targets.clear();
    this.records.clear();
    this.changed();
  }

  private forgetFailures(key: string): void {
    const topics = this.records.get(key);
    if (!topics) return;
    if (topics.state === 'failed') topics.refreshKey = '';
    topics.sessions.forEach((item: CompanionTopicSession): void => {
      if (item.failed) item.stamp = '';
    });
  }

  private async drain(): Promise<void> {
    if (this.reading) return;
    this.reading = true;
    try {
      while (await this.readNext()) {
        this.changed();
      }
    } finally {
      this.reading = false;
    }
  }

  private async readNext(): Promise<boolean> {
    for (const target of this.targets.values()) {
      const topics = this.records.get(target.key);
      if (!topics || topics.refreshKey !== target.refreshKey) {
        await this.readThreads(target, topics);
        if (!this.targets.has(target.key)) this.forgetFailures(target.key);
        return true;
      }
      const thread = topics.rows().slice(0, target.limit).find((row: CompanionThread): boolean =>
        topics.sessions.get(row.sessionId)?.stamp !== topicStamp(row));
      if (thread) {
        await this.readSession(target, topics, thread);
        if (!this.targets.has(target.key)) this.forgetFailures(target.key);
        return true;
      }
    }
    return false;
  }

  private async readThreads(target: CompanionTopicTarget, previous?: CompanionTopics): Promise<void> {
    const generation = this.generation;
    const next = new CompanionTopics();
    next.refreshKey = target.refreshKey;
    next.threads = previous?.threads ?? [];
    next.sessions = previous?.sessions ?? next.sessions;
    try {
      next.threads = companionThreads(await this.invoke(target.deviceId, COMPANION_THREAD_LIST,
        companionThreadRequest(target.botId, target.rootSessionId), (): boolean => generation === this.generation), target.rootSessionId);
    } catch (error) {
      if (companionThreadsUnsupported(error as Error)) next.threads = [];
      else next.state = 'failed';
    }
    if (generation === this.generation) this.records.set(target.key, next);
  }

  private async readSession(target: CompanionTopicTarget, topics: CompanionTopics, thread: CompanionThread): Promise<void> {
    const generation = this.generation;
    const next = new CompanionTopicSession();
    next.stamp = topicStamp(thread);
    try {
      const result = await this.invoke(target.deviceId, 'local-db:sessions:get', [thread.sessionId],
        (): boolean => generation === this.generation);
      if (result === undefined || result === null) next.failed = true;
      else next.session = companionThreadSession(result, thread.sessionId);
    } catch (_) {
      next.failed = true;
    }
    if (next.failed) next.session = topics.sessions.get(thread.sessionId)?.session;
    topics.sessions.set(thread.sessionId, next);
  }
}
