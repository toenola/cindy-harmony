import { invokeErrorCode } from '../device-link/InvokeError';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

export class MemoryReceipt {
  filename: string = '';
  title: string = '';
  scope: string = '';
}

export function projectMemoryReceipts(value: Object | undefined, write: boolean): MemoryReceipt[] {
  if (!Array.isArray(value)) return [];
  const receipts: MemoryReceipt[] = [];
  for (const valueRow of value as Object[]) {
    const row = recordOrEmpty(valueRow);
    if (write && (row['kind'] !== 'memory' || (row['action'] !== 'created' && row['action'] !== 'updated'))) continue;
    const filename = readStr(row, 'key');
    const title = readStr(row, 'title');
    if (!filename || !title) continue;
    const receipt = new MemoryReceipt();
    receipt.filename = filename;
    receipt.title = title;
    const scope = readStr(row, 'scope');
    if (scope === 'user' || scope === 'project') receipt.scope = scope;
    receipts.push(receipt);
  }
  return receipts;
}

export function visibleMemoryReceipts(rows: MemoryReceipt[], guest: boolean): MemoryReceipt[] {
  return guest ? rows.filter((receipt: MemoryReceipt): boolean => receipt.scope === 'project') : rows;
}

export function canOpenMemoryReceipt(receipt: MemoryReceipt, guest: boolean, companion: boolean): boolean {
  return !guest && (receipt.scope === 'user' || (receipt.scope === 'project' && !companion));
}

export class MemoryEntryTarget {
  filename: string = '';
  title: string = '';
  scope: string = '';
  workingDir: string = '';
  remoteHostId: string = '';
}

export class MakerMemoryEntry {
  filename: string = '';
  title: string = '';
  body: string = '';
  type: string = '';
  updatedAt: string = '';
}

export class MakerMemoryRead {
  scopeKey: string = '';
  scopeName: string = '';
  scopeKind: string = '';
  detail: MakerMemoryEntry = new MakerMemoryEntry();
}

export const MEMORY_TITLE_MAX = 100;
const MEMORY_BODY_MAX_BYTES = 8192;

export function normalizedMemoryTitle(title: string): string {
  return title.replace(/\s+/g, ' ').trim();
}

export function validateMemoryDraft(title: string, body: string): string {
  const normalized = normalizedMemoryTitle(title);
  const text = body.trim();
  if (!normalized || !text) return 'required';
  if (Array.from(normalized).length > MEMORY_TITLE_MAX) return 'too-long';
  let bytes = 0;
  for (let i = 0; i < text.length; i++) {
    const code = text.codePointAt(i) ?? 0;
    if (code > 0xffff) i += 1;
    bytes += code <= 0x7f ? 1 : (code <= 0x7ff ? 2 : (code <= 0xffff ? 3 : 4));
  }
  return bytes > MEMORY_BODY_MAX_BYTES ? 'too-long' : '';
}

export class MakerMemoryError extends Error {
  code: string;
  conflict: boolean;
  constructor(code: string, conflict: boolean = false) {
    super(code);
    this.code = code;
    this.conflict = conflict;
  }
}

function decodeDetail(value: Object | undefined): MakerMemoryEntry {
  const row = recordOrEmpty(value);
  if (typeof row['body'] !== 'string' || typeof row['title'] !== 'string' || !readStr(row, 'filename')
    || !readStr(row, 'updatedAt') || !['user', 'feedback', 'project', 'reference'].includes(readStr(row, 'type'))) {
    throw new MakerMemoryError('INVALID_RESPONSE');
  }
  const detail = new MakerMemoryEntry();
  detail.body = readStr(row, 'body');
  detail.title = readStr(row, 'title');
  detail.filename = readStr(row, 'filename');
  detail.type = readStr(row, 'type');
  detail.updatedAt = readStr(row, 'updatedAt');
  return detail;
}

export type MakerMemoryInvoke = (channel: string, args: Object[], current: () => boolean) => Promise<Object | undefined>;

export class MakerMemoryRemote {
  private invoke: MakerMemoryInvoke;
  private current: () => boolean;

  constructor(invoke: MakerMemoryInvoke, current: () => boolean) {
    this.invoke = invoke;
    this.current = current;
  }

  private async call(action: string, input: Record<string, Object>): Promise<Object | undefined> {
    if (!this.current()) throw new MakerMemoryError('CANCELLED');
    const client: Record<string, Object> = {};
    client['protocolVersion'] = 1;
    client['primitives'] = [];
    const request: Record<string, Object> = {};
    request['client'] = client;
    request['collectionId'] = 'maker-memory';
    request['actionId'] = action;
    request['input'] = input;
    let raw: Object | undefined = undefined;
    try {
      raw = await this.invoke('maker:remote-resources:invoke', [request], this.current);
    } catch (error) {
      const code = error instanceof Error ? invokeErrorCode(error) : '';
      if (code === 'NOT_FOUND' || code === 'UNSUPPORTED_CAPABILITY'
        || (!code && error instanceof Error && /(^|\s)(NOT_FOUND|UNSUPPORTED_CAPABILITY)(\s|:|$)/.test(error.message))) {
        throw new MakerMemoryError('UNSUPPORTED_CAPABILITY');
      }
      throw new MakerMemoryError('REQUEST_FAILED');
    }
    if (!this.current()) throw new MakerMemoryError('CANCELLED');
    const envelope = readObj(recordOrEmpty(raw), 'result');
    if (envelope['ok'] === true && envelope['value'] !== undefined) return envelope['value'];
    if (envelope['ok'] === false && typeof envelope['code'] === 'string' && typeof envelope['message'] === 'string') {
      const code = readStr(envelope, 'code');
      throw new MakerMemoryError(code, code === 'PRECONDITION_FAILED' && readStr(envelope, 'message').includes('bot-memory-changed'));
    }
    throw new MakerMemoryError('INVALID_RESPONSE');
  }

  async read(target: MemoryEntryTarget): Promise<MakerMemoryRead> {
    const input: Record<string, Object> = {};
    input['filename'] = target.filename;
    input['scope'] = target.scope;
    if (target.scope === 'project' && target.workingDir) {
      const task: Record<string, Object> = {};
      task['workingDir'] = target.workingDir;
      if (target.remoteHostId) task['remoteHostId'] = target.remoteHostId;
      input['task'] = task;
    }
    return this.readInput(input);
  }

  async readLatest(scopeKey: string, filename: string): Promise<MakerMemoryRead> {
    const input: Record<string, Object> = {};
    input['scopeKey'] = scopeKey;
    input['filename'] = filename;
    return this.readInput(input);
  }

  private async readInput(input: Record<string, Object>): Promise<MakerMemoryRead> {
    const value = recordOrEmpty(await this.call('read', input));
    const scopeKey = readStr(value, 'scopeKey');
    if (!scopeKey) throw new MakerMemoryError('INVALID_RESPONSE');
    const out = new MakerMemoryRead();
    const scope = readObj(value, 'scope');
    out.scopeKey = scopeKey;
    out.scopeKind = readStr(scope, 'kind');
    out.scopeName = readStr(scope, 'name');
    out.detail = decodeDetail(value['detail']);
    return out;
  }

  private mutationInput(scopeKey: string, base: MakerMemoryEntry): Record<string, Object> {
    const input: Record<string, Object> = {};
    input['scopeKey'] = scopeKey;
    input['filename'] = base.filename;
    input['expectedUpdatedAt'] = base.updatedAt;
    return input;
  }

  async update(scopeKey: string, base: MakerMemoryEntry, title: string, body: string): Promise<MakerMemoryEntry> {
    const input = this.mutationInput(scopeKey, base);
    input['title'] = title;
    input['body'] = body;
    return decodeDetail(await this.call('update', input));
  }

  async remove(scopeKey: string, base: MakerMemoryEntry): Promise<void> {
    await this.call('delete', this.mutationInput(scopeKey, base));
  }
}
