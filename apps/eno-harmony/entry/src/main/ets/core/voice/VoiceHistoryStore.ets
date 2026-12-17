import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { normalizeVoiceHistory } from './VoiceRefinement';
import { voiceDiagnostic, VoiceDiagnosticEvent } from './VoiceDiagnostics';

const KEY = 'history.v1';

class HistoryShard {
  host: string = '';
  entries: string[] = [];
}

class HistorySnapshot {
  owner: string = '';
  hosts: HistoryShard[] = [];
}

/** One bounded app-private snapshot. Write and logout share the same mutation queue. */
export class VoiceHistoryStore {
  private store: preferences.Preferences | undefined = undefined;
  private snapshot: HistorySnapshot = new HistorySnapshot();
  private tail: Promise<void> = Promise.resolve();
  private generation: number = 0;

  async init(context: common.Context): Promise<void> {
    try {
      const store = await preferences.getPreferences(context, { name: 'cindy_voice_history' });
      this.store = store;
      const value = await store.get(KEY, '');
      if (typeof value !== 'string' || !value || value.length > 110000) return;
      const parsed = JSON.parse(value) as HistorySnapshot;
      if (typeof parsed.owner !== 'string' || !Array.isArray(parsed.hosts)) return;
      this.snapshot.owner = parsed.owner;
      for (const shard of parsed.hosts.slice(0, 8)) {
        if (!shard || typeof shard.host !== 'string' || !Array.isArray(shard.entries)) continue;
        const safe = new HistoryShard();
        safe.host = shard.host;
        safe.entries = normalizeVoiceHistory(shard.entries);
        this.snapshot.hosts.push(safe);
      }
    } catch (_) { voiceDiagnostic(VoiceDiagnosticEvent.HistoryUnavailable); }
  }

  read(owner: string, host: string): string[] {
    if (!owner || !host || owner !== this.snapshot.owner) return [];
    return this.snapshot.hosts.find((row: HistoryShard): boolean => row.host === host)?.entries.slice() ?? [];
  }

  record(owner: string, host: string, text: string, current: () => boolean): Promise<void> {
    if (!owner || !host || !text.trim() || !current()) return Promise.resolve();
    const generation = this.generation;
    this.tail = this.tail.then(async (): Promise<void> => {
      if (generation !== this.generation || !current()) return;
      if (this.snapshot.owner !== owner) {
        this.snapshot = new HistorySnapshot();
        this.snapshot.owner = owner;
      }
      const row = new HistoryShard();
      row.host = host;
      row.entries = normalizeVoiceHistory([text].concat(this.read(owner, host)));
      this.snapshot.hosts = [row].concat(this.snapshot.hosts.filter((item: HistoryShard): boolean => item.host !== host)).slice(0, 8);
      const store = this.store;
      if (store) { await store.put(KEY, JSON.stringify(this.snapshot)); await store.flush(); }
    }).catch((): void => voiceDiagnostic(VoiceDiagnosticEvent.HistoryUnavailable));
    return this.tail;
  }

  replaceLatest(owner: string, host: string, fromText: string, toText: string, current: () => boolean): Promise<void> {
    const generation = this.generation;
    this.tail = this.tail.then(async (): Promise<void> => {
      if (!owner || !host || generation !== this.generation || owner !== this.snapshot.owner || !current()) return;
      const row = this.snapshot.hosts.find((item: HistoryShard): boolean => item.host === host);
      const previous = normalizeVoiceHistory([fromText])[0];
      if (!row || !previous || !toText.trim()) return;
      const index = row.entries.indexOf(previous);
      if (index < 0) return;
      row.entries[index] = toText;
      row.entries = normalizeVoiceHistory(row.entries);
      if (this.store) { await this.store.put(KEY, JSON.stringify(this.snapshot)); await this.store.flush(); }
    }).catch((): void => voiceDiagnostic(VoiceDiagnosticEvent.HistoryUnavailable));
    return this.tail;
  }

  clear(): Promise<void> {
    this.generation++;
    this.snapshot = new HistorySnapshot();
    this.tail = this.tail.then(async (): Promise<void> => {
      const store = this.store;
      if (store) { await store.delete(KEY); await store.flush(); }
    }).catch((): void => voiceDiagnostic(VoiceDiagnosticEvent.HistoryUnavailable));
    return this.tail;
  }
}

const history = new VoiceHistoryStore();
export function getVoiceHistoryStore(): VoiceHistoryStore { return history; }
