/**
 * 本机待确认输入的写穿账本。每条输入独立原子替换，进程重启后只恢复为待核对气泡，
 * 绝不根据文件存在自动调用 maker:input:enqueue。
 */
import { CompanionTopic } from '../tasks/CompanionTopic';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

const MAX_RECORD_BYTES = 2 * 1024 * 1024;
const DIRECTORY_NAME = 'cindy-input-outbox-v1';

function utf8ByteLength(value: string): number {
  let bytes = 0;
  for (let i = 0; i < value.length; i++) {
    const code = value.codePointAt(i) ?? 0;
    if (code > 0xffff) i += 1;
    bytes += code <= 0x7f ? 1 : (code <= 0x7ff ? 2 : (code <= 0xffff ? 3 : 4));
  }
  return bytes;
}

export class PersistedInput {
  topic?: CompanionTopic;
  accountId: string = '';
  deviceId: string = '';
  sessionId: string = '';
  item: Record<string, Object> = {};
  sendStarted: boolean = false;
  connectionRecovery: string = '';
  sendAtMs: number = 0;
  deferredOrdinal: number = 0;
  creation: string = '';
  firstAccepted: boolean = false;
}

class PersistedInputWire {
  topic?: CompanionTopic;
  version: number = 1;
  accountId: string = '';
  deviceId: string = '';
  sessionId: string = '';
  item: Record<string, Object> = {};
  sendStarted: boolean = false;
  connectionRecovery: string = '';
  sendAtMs: number = 0;
  deferredOrdinal: number = 0;
  creation: string = '';
  firstAccepted: boolean = false;
}

function recordName(accountId: string, deviceId: string, sessionId: string, clientId: string): string {
  const identity = JSON.stringify([accountId, deviceId, sessionId, clientId]);
  let a = 2166136261;
  let b = 5381;
  for (let i = 0; i < identity.length; i++) {
    a = Math.imul(a ^ identity.charCodeAt(i), 16777619);
    b = Math.imul(b, 33) ^ identity.charCodeAt(i);
  }
  return `${(a >>> 0).toString(16)}-${(b >>> 0).toString(16)}.json`;
}

export interface InputOutboxFilePort {
  mkdir(path: string): void;
  list(path: string): string[];
  readText(path: string): string | undefined;
  writeAtomic(temp: string, path: string, raw: string): void;
  unlink(path: string): void;
}

class NativeInputOutboxFiles implements InputOutboxFilePort {
  mkdir(path: string): void { fileIo.mkdirSync(path); }
  list(path: string): string[] { return fileIo.listFileSync(path); }
  readText(path: string): string | undefined {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const size = fileIo.statSync(file.fd).size;
      if (size <= 0 || size > MAX_RECORD_BYTES) return undefined;
      const buffer = new ArrayBuffer(size);
      if (fileIo.readSync(file.fd, buffer) !== size) return undefined;
      return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer));
    } finally { fileIo.closeSync(file); }
  }
  writeAtomic(temp: string, path: string, raw: string): void {
    const file = fileIo.openSync(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try { fileIo.writeSync(file.fd, raw); } finally { fileIo.closeSync(file); }
    fileIo.renameSync(temp, path);
  }
  unlink(path: string): void { fileIo.unlinkSync(path); }
}

export class PersistentInputOutbox {
  topicFor?: (device: string, session: string) => CompanionTopic | undefined;
  private directory: string = '';
  private accountId: string = '';
  private records: Map<string, PersistedInput> = new Map();
  private unloaded: Set<string> = new Set();

  private readonly files: InputOutboxFilePort;

  constructor(files: InputOutboxFilePort = new NativeInputOutboxFiles()) { this.files = files; }

  init(context: common.Context): void { this.initFilesDir(context.filesDir); }

  initFilesDir(filesDir: string): void {
    this.directory = `${filesDir}/${DIRECTORY_NAME}`;
    try { this.files.mkdir(this.directory); } catch (_error) { }
  }

  private editLockName(device: string, session: string, id: string): string {
    return 'lock-' + recordName(this.accountId, device, session, id);
  }

  saveEditLock(device: string, session: string, client: string, id: string): void {
    if (!this.directory) return;
    if (!this.accountId) throw new Error('发件箱未就绪，请稍后重试');
    const path = this.directory + '/' + this.editLockName(device, session, id);
    this.files.writeAtomic(path + '.tmp', path, JSON.stringify([this.accountId, device, session, client, id]));
  }

  removeEditLock(device: string, session: string, id: string): void {
    if (!this.directory || !this.accountId) return;
    try { this.files.unlink(this.directory + '/' + this.editLockName(device, session, id)); } catch (_) {}
  }

  setAccountScope(accountId: string, restoreLock?: (device: string, session: string, client: string, id: string) => void): void {
    this.accountId = accountId;
    this.records.clear();
    this.unloaded.clear();
    if (!accountId || !this.directory) return;
    let names: string[] = [];
    try { names = this.files.list(this.directory); } catch (_error) { return; }
    for (const name of names) {
      if (restoreLock && name.startsWith('lock-') && name.endsWith('.json')) {
        try {
          const raw = this.files.readText(this.directory + '/' + name);
          if (!raw) continue;
          const row = JSON.parse(raw) as string[];
          if (Array.isArray(row) && row.length === 5 && row.every((field: string): boolean => typeof field === 'string' && !!field)
            && row[0] === accountId && name === this.editLockName(row[1], row[2], row[4])) {
            restoreLock(row[1], row[2], row[3], row[4]);
          }
        } catch (_) {}
        continue;
      }
      if (!/^[0-9a-f]+-[0-9a-f]+\.json$/.test(name)) continue;
      this.unloaded.add(name);
      try {
        const path = `${this.directory}/${name}`;
        const raw = this.files.readText(path);
        if (raw === undefined) continue;
        const parsed = JSON.parse(raw) as Record<string, Object>;
        if (parsed['version'] !== 1 || parsed['accountId'] !== accountId
          || typeof parsed['deviceId'] !== 'string' || typeof parsed['sessionId'] !== 'string'
          || parsed['item'] === null || typeof parsed['item'] !== 'object') continue;
        const source = parsed['item'] as Record<string, Object>;
        if (typeof source['clientId'] !== 'string' || typeof source['text'] !== 'string'
          || typeof source['persistedContent'] !== 'string') continue;
        const record = new PersistedInput();
        record.accountId = accountId;
        record.deviceId = parsed['deviceId'] as string;
        record.sessionId = parsed['sessionId'] as string;
        record.item = source;
        record.topic = parsed['topic'] as CompanionTopic;
        record.sendStarted = parsed['sendStarted'] === true;
        if (typeof parsed['connectionRecovery'] === 'string') record.connectionRecovery = parsed['connectionRecovery'] as string;
        record.creation = typeof parsed['creation'] === 'string' ? parsed['creation'] as string : '';
        record.firstAccepted = parsed['firstAccepted'] === true;
        if (typeof parsed['sendAtMs'] === 'number') record.sendAtMs = parsed['sendAtMs'] as number;
        const ordinal = parsed['deferredOrdinal'];
        if (typeof ordinal === 'number' && Number.isSafeInteger(ordinal) && ordinal > 0) {
          record.deferredOrdinal = ordinal;
        }
        if (name !== recordName(accountId, record.deviceId, record.sessionId, source['clientId'] as string)) continue;
        this.records.set(name, record);
        this.unloaded.delete(name);
      } catch (_error) { }
    }
  }

  topicBinding(device: string, session: string, client: string): CompanionTopic | undefined {
    const record = this.records.get(recordName(this.accountId, device, session, client));
    return record ? record.topic : this.topicFor?.(device, session);
  }

  forSession(deviceId: string, sessionId: string): PersistedInput[] {
    const rows: PersistedInput[] = [];
    this.records.forEach((record: PersistedInput) => {
      if (record.accountId === this.accountId && record.deviceId === deviceId && record.sessionId === sessionId) {
        rows.push(record);
      }
    });
    rows.sort((a: PersistedInput, b: PersistedInput) => {
      if (a.deferredOrdinal > 0 || b.deferredOrdinal > 0) return a.deferredOrdinal - b.deferredOrdinal;
      const aChat = a.item['chatMessage'] as Record<string, Object>;
      const bChat = b.item['chatMessage'] as Record<string, Object>;
      return String(aChat?.['createdAt'] ?? '').localeCompare(String(bChat?.['createdAt'] ?? ''));
    });
    return rows;
  }

  sendTime(deviceId: string, sessionId: string, clientId: string): number {
    return this.records.get(recordName(this.accountId, deviceId, sessionId, clientId))?.sendAtMs || Date.now();
  }

  put(deviceId: string, sessionId: string, item: Record<string, Object>, sendStarted: boolean,
    deferred: boolean = false, creation: string = '', firstAccepted: boolean = false, sendAtMs: number = 0,
    connectionRecovery: string = ''): void {
    // 独立的纯逻辑 Local Test 不启动 Ability，也不装配文件存储。
    // 正式 AppServices.init 总是先调用 init，落盘错误仍会阻止发送前清空输入。
    if (!this.directory) return;
    const clientId = item['clientId'];
    if (!this.accountId || !deviceId || !sessionId || typeof clientId !== 'string' || !clientId) {
      throw new Error('发件箱未就绪，请稍后重试');
    }
    const record = new PersistedInput();
    record.accountId = this.accountId;
    record.deviceId = deviceId;
    record.sessionId = sessionId;
    record.item = item;
    record.sendStarted = sendStarted;
    record.connectionRecovery = connectionRecovery;
    const name = recordName(this.accountId, deviceId, sessionId, clientId);
    const previous = this.records.get(name);
    record.topic = previous ? previous.topic : this.topicFor?.(deviceId, sessionId);
    record.creation = creation || previous?.creation || '';
    record.firstAccepted = firstAccepted || previous?.firstAccepted === true;
    record.sendAtMs = previous?.sendAtMs || sendAtMs;
    record.deferredOrdinal = previous?.deferredOrdinal ?? 0;
    if (deferred && record.deferredOrdinal === 0) {
      const rows = this.forSession(deviceId, sessionId);
      record.deferredOrdinal = (rows[rows.length - 1]?.deferredOrdinal ?? 0) + 1;
    }
    const wire = new PersistedInputWire();
    wire.accountId = record.accountId;
    wire.deviceId = deviceId;
    wire.sessionId = sessionId;
    wire.item = item;
    wire.topic = record.topic;
    wire.sendStarted = sendStarted;
    wire.connectionRecovery = connectionRecovery;
    wire.sendAtMs = record.sendAtMs;
    wire.creation = record.creation;
    wire.firstAccepted = record.firstAccepted;
    wire.deferredOrdinal = record.deferredOrdinal;
    const raw = JSON.stringify(wire);
    if (utf8ByteLength(raw) > MAX_RECORD_BYTES) throw new Error('待发送内容过大，无法保存发件箱');
    const path = `${this.directory}/${name}`;
    const temp = `${path}.tmp`;
    try {
      this.files.writeAtomic(temp, path, raw);
      this.records.set(name, record);
    } catch (_error) {
      try { this.files.unlink(temp); } catch (_ignored) { }
      throw new Error('发件箱保存失败，请稍后重试');
    }
  }

  /** Only for a reservation proven not dispatched. Unlike accepted-input GC, failure is fatal.
   * API26 @ohos.file.fs unlinkSync: 13900002 is precisely ENOENT. */
  removeReservedStrict(deviceId: string, sessionId: string, clientId: string): void {
    if (!this.directory) return; // Existing pure-logic tests have no native disk configured.
    if (!this.accountId || !deviceId || !sessionId || !clientId) throw new Error('INPUT_OUTBOX_NOT_READY');
    const name = recordName(this.accountId, deviceId, sessionId, clientId);
    if (this.records.get(name)?.sendStarted) throw new Error('INPUT_RESERVATION_DISPATCH_UNKNOWN');
    try { this.files.unlink(`${this.directory}/${name}`); }
    catch (error) {
      const raw = error as Record<string, Object>;
      if (raw === null || typeof raw !== 'object' || raw['code'] !== 13900002) throw new Error('INPUT_RESERVATION_DELETE_FAILED');
    }
    this.records.delete(name);
  }

  creationRecords(): PersistedInput[] {
    return Array.from(this.records.values()).filter((record: PersistedInput): boolean => record.creation.length > 0);
  }

  acceptCreationFirst(deviceId: string, sessionId: string, clientId: string): void {
    const row = this.records.get(recordName(this.accountId, deviceId, sessionId, clientId));
    if (row !== undefined && row.creation && !row.firstAccepted) {
      this.put(deviceId, sessionId, row.item, row.sendStarted, false, row.creation, true);
    }
  }

  remove(deviceId: string, sessionId: string, clientId: string, releaseCreation: boolean = false): void {
    if (!this.accountId || !this.directory) return;
    const name = recordName(this.accountId, deviceId, sessionId, clientId);
    if (this.records.get(name)?.creation && !releaseCreation) return;
    const recorded = this.records.delete(name);
    if (!recorded && !this.unloaded.delete(name)) return;
    try { this.files.unlink(`${this.directory}/${name}`); } catch (_error) { }
  }

  clear(): void {
    this.records.clear();
    this.accountId = '';
    if (!this.directory) return;
    try {
      const names = this.files.list(this.directory);
      for (const name of names) {
        if (/^[0-9a-f]+-[0-9a-f]+\.json(\.tmp)?$/.test(name)) {
          try { this.files.unlink(`${this.directory}/${name}`); } catch (_error) { }
        }
      }
    } catch (_error) { }
  }
}
