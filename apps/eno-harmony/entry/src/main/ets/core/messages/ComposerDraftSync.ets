import { common } from '@kit.AbilityKit';
import { SecureStore } from '../storage/SecureStore';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

export const DRAFT_NEW = '__new__';
export const DRAFT_CHANGED = 'maker:composer-draft:changed';
export const DRAFT_GET = 'maker:composer-draft:get';
export const DRAFT_MUTATE = 'maker:composer-draft:mutate';
const TEXT_DELAY = 400;
const STORAGE_DELAY = 250;
const UNSUPPORTED_TTL = 15 * 60_000;
const MAX_TEXT_CHARS = 256 * 1024;
export const DRAFT_FILE_LIMIT = 20 * 1024 * 1024;

export class DraftAttachment {
  id: string = '';
  name: string = '';
  category: string = '';
  size: number = 0;
  mimeType: string = '';
  ext: string = '';
  originalName: string = '';
  mediaUrl: string = '';
  stagedPath: string = '';
  remoteRef: string = '';
}

class DraftWrite {
  revision: number = 0;
  text: string = '';
  updatedAt: number = 0;
}

class DraftClear {
  reason: string = '';
  updatedAt: number = 0;
  revision: number = 0;
}

class DraftState {
  clearRevision: number = -1;
  revision: number = 0;
  text: string = '';
  attachments: DraftAttachment[] = [];
  dirty: DraftWrite | null = null;
  clear: DraftClear | null = null;
  removals: string[] = [];
}

class DeferredDraft {
  snapshot: Record<string, Object> = {};
  op: string = '';
  clear: Record<string, Object> | null = null;
  hydrate: boolean = false;
}

export class DraftComposerPorts {
  text: () => string = (): string => '';
  applyText: (text: string) => void = (_text: string): void => {};
  applyAttachments: (attachments: DraftAttachment[], previousIds: string[]) => void =
    (_attachments: DraftAttachment[], _previousIds: string[]): void => {};
  cleared: () => void = (): void => {};
  paused: () => boolean = (): boolean => false;
  composing: () => boolean = (): boolean => false;
}

export type DraftInvoke = (device: string, channel: string, args: Object[]) => Promise<Object | undefined>;

export function validDraftKey(key: string): boolean {
  return key === DRAFT_NEW || (key.length > 0 && key.length <= 128
    && !key.startsWith('__') && !key.includes(':') && !/[\u0000-\u001f\u007f]/.test(key));
}

function parseDraftAttachments(value: Object | undefined): DraftAttachment[] {
  if (!Array.isArray(value)) return [];
  const out: DraftAttachment[] = [];
  for (const item of value as Object[]) {
    const row = recordOrEmpty(item);
    const id = readStr(row, 'id');
    const name = readStr(row, 'name');
    const category = readStr(row, 'category');
    const size = row['size'];
    if (!id || id.length > 128 || !name || name.length > 512 || typeof size !== 'number'
      || !Number.isFinite(size) || size < 0 || !['image', 'pdf', 'audio', 'video', 'text', 'file'].includes(category)) continue;
    const mediaUrl = readStr(row, 'mediaUrl');
    const stagedPath = readStr(row, 'stagedPath');
    const blob = /^cindy-media:\/\/blobs\/[0-9a-f]{64}\.[a-z0-9]{1,10}$/i.test(mediaUrl);
    if (!blob && (!stagedPath || stagedPath.length > 2048 || category === 'image')) continue;
    const attachment = new DraftAttachment();
    attachment.id = id;
    attachment.name = name;
    attachment.category = category;
    attachment.size = size;
    attachment.mimeType = readStr(row, 'mimeType') || 'application/octet-stream';
    attachment.ext = readStr(row, 'ext');
    attachment.originalName = readStr(row, 'originalName');
    attachment.mediaUrl = blob ? mediaUrl : '';
    attachment.stagedPath = stagedPath;
    out.push(attachment);
    if (out.length === 20) break;
  }
  return out;
}

function draftRevision(row: Record<string, Object>): number {
  const value = row['revision'];
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0 ? value : -1;
}

function unsupportedDraftError(error: Object): boolean {
  const row = recordOrEmpty(error);
  const code = readStr(row, 'code');
  const message = error instanceof Error ? error.message : '';
  return code === 'CHANNEL_NOT_ALLOWED' || message.includes('CHANNEL_NOT_ALLOWED')
    || message.includes('No handler registered');
}

function draftStorageKey(owner: string, device: string, session: string): string {
  return 'composer.synced.v1.' + encodeURIComponent(JSON.stringify([owner, device, session]));
}

export class ComposerDraftSync {
  private store: SecureStore = new SecureStore();
  private bindings: Set<DraftSyncBinding> = new Set();
  private leases: Map<string, DraftSyncBinding> = new Map();
  private unsupported: Map<string, number> = new Map();
  private writes: Map<string, Promise<void>> = new Map();
  private memory: Map<string, string> = new Map();
  invoke: DraftInvoke = async (): Promise<Object | undefined> => undefined;

  init(context: common.Context): Promise<void> { return this.store.init(context); }

  bind(owner: string, device: string, session: string, current: () => boolean,
    ports: DraftComposerPorts): DraftSyncBinding {
    const key = draftStorageKey(owner, device, session);
    this.leases.get(key)?.flushStorage();
    const binding = new DraftSyncBinding(this, owner, device, session, current, ports);
    this.leases.set(key, binding);
    this.bindings.add(binding);
    return binding;
  }

  release(binding: DraftSyncBinding): void { this.bindings.delete(binding); }

  owns(binding: DraftSyncBinding): boolean {
    return this.leases.get(binding.storageKey) === binding;
  }

  settled(binding: DraftSyncBinding): void {
    if (!this.bindings.has(binding) && this.owns(binding)) this.leases.delete(binding.storageKey);
  }

  private ownerPrefix(account: string): string {
    const owner = JSON.stringify([account]).slice(0, -1) + ',';
    return 'composer.synced.v1.' + encodeURIComponent(JSON.stringify([owner]).slice(0, -2));
  }

  async flushOwner(account: string): Promise<void> {
    const prefix = this.ownerPrefix(account);
    this.bindings.forEach((binding: DraftSyncBinding): void => {
      if (binding.storageKey.startsWith(prefix)) binding.flushStorage();
    });
    const writes: Promise<void>[] = [];
    this.writes.forEach((write: Promise<void>, key: string): void => {
      if (key.startsWith(prefix)) writes.push(write);
    });
    await Promise.all(writes);
  }

  async clearOwner(account: string): Promise<void> {
    const prefix = this.ownerPrefix(account);
    this.leases.forEach((binding: DraftSyncBinding, key: string): void => {
      if (key.startsWith(prefix)) {
        this.leases.delete(key);
        this.bindings.delete(binding);
      }
    });
    await this.flushOwner(account);
    for (const key of this.memory.keys()) if (key.startsWith(prefix)) this.memory.delete(key);
    await this.store.removeKeysWithPrefix(prefix);
  }

  flushAll(): void {
    this.bindings.forEach((binding: DraftSyncBinding): void => binding.flush());
  }

  receive(device: string, value: Object | undefined): void {
    const raw = recordOrEmpty(value);
    const session = readStr(raw, 'sessionKey');
    const op = readStr(raw, 'op');
    if (!validDraftKey(session) || !['setText', 'addAttachment', 'removeAttachment', 'clear'].includes(op)) return;
    this.bindings.forEach((binding: DraftSyncBinding) => {
      if (binding.device === device && binding.session === session) binding.push(raw, op);
    });
  }

  isUnsupported(key: string): boolean {
    const expiry = this.unsupported.get(key);
    if (expiry === undefined) return false;
    if (expiry > Date.now()) return true;
    this.unsupported.delete(key);
    return false;
  }

  markUnsupported(key: string): void {
    this.unsupported.delete(key);
    this.unsupported.set(key, Date.now() + UNSUPPORTED_TTL);
    if (this.unsupported.size > 256) {
      for (const oldest of this.unsupported.keys()) {
        this.unsupported.delete(oldest);
        break;
      }
    }
  }

  async read(key: string): Promise<DraftState | null> {
    const raw = this.memory.get(key) ?? await this.store.get(key, '');
    const current = this.memory.get(key) ?? raw;
    return current ? JSON.parse(current) as DraftState : null;
  }

  save(key: string, state: DraftState): void {
    const value = JSON.stringify(state);
    this.memory.set(key, value);
    if (this.memory.size > 200) {
      for (const oldest of this.memory.keys()) { this.memory.delete(oldest); break; }
    }
    const prior = this.writes.get(key) ?? Promise.resolve();
    const next = prior.catch(() => {}).then((): Promise<void> => this.store.set(key, value));
    this.writes.set(key, next);
    const done = (): void => { if (this.writes.get(key) === next) this.writes.delete(key); };
    void next.then(done, done);
  }
}

export class DraftSyncBinding {
  private state: DraftState = new DraftState();
  private readonly cacheKey: string;
  private readonly peerKey: string;
  private loaded: Promise<void>;
  private connection: string = '';
  private needsRead: boolean = false;
  private supported: boolean = false;
  private active: boolean = true;
  private busy: boolean = false;
  private rerun: boolean = false;
  private textReady: boolean = false;
  private textTimer: number = -1;
  private storageTimer: number = -1;
  private latestAttachments: DraftAttachment[] = [];
  private additions: Map<string, DraftAttachment> = new Map();
  private clearing: boolean = false;
  private inFlightAdd: string = '';
  private contentEpoch: number = 0;
  private applying: boolean = false;
  private deferred: DeferredDraft | null = null;

  private readonly service: ComposerDraftSync;
  readonly owner: string;
  readonly device: string;
  readonly session: string;
  private readonly current: () => boolean;
  private readonly ports: DraftComposerPorts;

  constructor(service: ComposerDraftSync, owner: string, device: string, session: string,
    current: () => boolean, ports: DraftComposerPorts) {
    this.service = service;
    this.owner = owner;
    this.device = device;
    this.session = session;
    this.current = current;
    this.ports = ports;
    this.peerKey = JSON.stringify([owner, device]);
    this.cacheKey = draftStorageKey(owner, device, session);
    this.loaded = this.load();
  }

  get storageKey(): string { return this.cacheKey; }
  get established(): boolean { return this.supported && !this.ports.paused(); }
  get materializingAttachmentId(): string { return this.inFlightAdd; }

  private async load(): Promise<void> {
    const saved = await this.service.read(this.cacheKey).catch((): null => null);
    if (!this.active || !this.owned() || saved === null) return;
    const dirty = this.state.dirty;
    const pendingClear = this.state.clear;
    if (pendingClear !== null) return;
    const removals = this.state.removals;
    this.state = saved;
    this.state.clearRevision = saved.clearRevision ?? -1;
    if (removals.length > 0) this.state.removals = Array.from(new Set(saved.removals.concat(removals)));
    if (dirty !== null) {
      this.state.dirty = dirty;
      this.state.text = dirty.text;
    }
    this.applySaved();
    if (this.state.dirty !== null && this.textTimer < 0) this.textReady = true;
  }

  private applySaved(): void {
    if (!this.active || !this.owned() || this.ports.paused() || this.ports.composing()) return;
    this.applying = true;
    try {
      if (!this.ports.text().trim() && this.state.text.trim()) this.ports.applyText(this.state.text);
      if (this.state.attachments.length > 0) this.ports.applyAttachments(this.state.attachments, []);
    } finally { this.applying = false; }
  }

  private persist(immediate: boolean = false): void {
    if (this.storageTimer >= 0) clearTimeout(this.storageTimer);
    this.storageTimer = -1;
    if (immediate || !this.active) this.service.save(this.cacheKey, this.state);
    else this.storageTimer = setTimeout(() => {
      this.storageTimer = -1;
      if (this.owned()) this.service.save(this.cacheKey, this.state);
    }, STORAGE_DELAY);
  }

  updateConnection(identity: string): void {
    if (this.connection !== identity) {
      this.connection = identity;
      this.deferred = null;
      this.needsRead = identity.length > 0;
      this.supported = false;
      if (this.state.dirty !== null) this.textReady = true;
      this.drive();
    }
  }

  committedText(text: string): void {
    if (!this.active || !this.owned() || this.applying || this.ports.paused() || this.ports.composing()
      || text.length > MAX_TEXT_CHARS) return;
    if (this.state.text === text && (this.state.dirty !== null || this.state.revision > 0)) return;
    const dirty = new DraftWrite();
    dirty.revision = this.state.revision;
    dirty.text = text;
    dirty.updatedAt = Date.now();
    this.state.text = text;
    this.state.dirty = dirty;
    this.persist();
    if (this.textTimer >= 0) clearTimeout(this.textTimer);
    this.textReady = false;
    this.textTimer = setTimeout(() => {
      this.textTimer = -1;
      this.textReady = true;
      this.drive();
    }, TEXT_DELAY);
  }

  changedAttachments(attachments: DraftAttachment[]): void {
    if (!this.active || !this.owned() || this.applying || this.ports.paused()) return;
    this.latestAttachments = attachments;
    if (!this.connection) return;
    for (const attachment of attachments) {
      if (!attachment.remoteRef || this.state.removals.includes(attachment.id) || (attachment.category !== 'image' && attachment.size > DRAFT_FILE_LIMIT)
        || this.state.attachments.some((item: DraftAttachment): boolean => item.id === attachment.id)
        || this.inFlightAdd === attachment.id) continue;
      this.additions.set(attachment.id, attachment);
    }
    if (this.additions.size > 0) this.drive();
  }

  removeAttachment(id: string): void {
    if (!this.active || !this.owned() || this.applying || this.ports.paused() || !id) return;
    this.additions.delete(id);
    const synced = this.state.attachments.some((item: DraftAttachment): boolean => item.id === id);
    if (!synced && this.inFlightAdd !== id) return;
    this.state.attachments = this.state.attachments.filter((item: DraftAttachment): boolean => item.id !== id);
    if (!this.state.removals.includes(id)) this.state.removals.push(id);
    this.persist(true);
    this.drive();
  }

  clear(reason: string): void {
    if (!this.active || !this.owned() || this.applying || this.ports.paused()) return;
    if (this.textTimer >= 0) clearTimeout(this.textTimer);
    this.textTimer = -1;
    this.textReady = false;
    this.contentEpoch++;
    this.deferred = null;
    const clear = new DraftClear();
    clear.reason = reason;
    clear.updatedAt = Date.now();
    clear.revision = this.state.revision;
    this.state.clear = clear;
    this.state.dirty = null;
    this.state.text = '';
    this.state.attachments = [];
    this.state.removals = [];
    this.additions.clear();
    this.latestAttachments = [];
    this.persist(true);
    this.drive();
  }

  resume(): void {
    const deferred = this.deferred;
    if (deferred !== null && !this.ports.paused() && !this.ports.composing()) {
      this.deferred = null;
      if (this.active && this.owned() && this.connection) {
        this.supported = true;
        if (deferred.clear !== null) this.apply(deferred.clear, 'clear');
        if (deferred.op !== 'clear') this.apply(deferred.snapshot, deferred.hydrate ? 'hydrate' : deferred.op);
      }
    }
    this.drive();
  }

  flushStorage(): void {
    if (this.storageTimer >= 0 && this.owned()) this.persist(true);
  }

  flush(): void {
    if (this.textTimer >= 0) clearTimeout(this.textTimer);
    this.textTimer = -1;
    this.textReady = true;
    if (this.storageTimer >= 0 && this.owned()) this.persist(true);
    this.drive();
  }

  close(): void {
    this.flush();
    this.active = false;
    this.service.release(this);
    if (!this.busy) this.service.settled(this);
  }

  push(raw: Record<string, Object>, op: string): void {
    if (!this.active || !this.owned() || !this.connection) return;
    const revision = draftRevision(raw);
    if (revision < 0 || revision < this.state.revision) return;
    const draft = readObj(raw, 'draft');
    if (raw['draft'] !== undefined && raw['draft'] !== null && draft['sessionKey'] !== this.session) return;
    if (this.ports.paused() || this.ports.composing()) {
      this.defer(raw, op);
      return;
    }
    this.supported = true;
    this.apply(raw, op);
    this.drive();
  }

  private defer(raw: Record<string, Object>, op: string): void {
    const revision = draftRevision(raw);
    const next = this.deferred ?? new DeferredDraft();
    if (op === 'hydrate') next.hydrate = true;
    if (revision < this.state.revision) return;
    if (op === 'clear' && (next.clear === null || revision >= draftRevision(next.clear))) {
      next.clear = raw;
      next.hydrate = true;
    }
    if (revision < draftRevision(next.snapshot)) return;
    next.snapshot = raw;
    next.op = op;
    if (op === 'setText') next.hydrate = true;
    this.deferred = next;
  }

  private apply(raw: Record<string, Object>, op: string): void {
    const revision = draftRevision(raw);
    if (revision < this.state.revision || revision <= this.state.clearRevision) return;
    this.state.revision = revision;
    if (op === 'clear') {
      if (this.clearing || this.state.clear !== null) return;
      const updatedAt = raw['updatedAt'] ?? raw['clearedAt'];
      const dirty = this.state.dirty;
      if (dirty !== null && (dirty.revision >= revision || (typeof updatedAt === 'number' && dirty.updatedAt >= updatedAt))) {
        dirty.revision = Math.max(dirty.revision, revision);
        this.persist();
        return;
      }
      this.contentEpoch++;
      this.state = new DraftState();
      this.state.clearRevision = revision;
      this.state.revision = revision;
      this.additions.clear();
      this.latestAttachments = [];
      this.applying = true;
      try { if (this.active) this.ports.cleared(); } finally { this.applying = false; }
      this.persist(true);
      return;
    }
    if (this.state.clear !== null) return;
    const draft = readObj(raw, 'draft');
    const textValue = draft['text'];
    if (textValue !== undefined && (typeof textValue !== 'string' || textValue.length > MAX_TEXT_CHARS)) return;
    const previous = this.state.attachments.map((item: DraftAttachment): string => item.id);
    this.state.attachments = parseDraftAttachments(draft['attachments'])
      .filter((item: DraftAttachment): boolean => !this.state.removals.includes(item.id));
    this.applying = true;
    try {
      if (this.active) this.ports.applyAttachments(this.state.attachments, previous);
      if ((op === 'hydrate' || op === 'setText') && this.state.dirty === null) {
        this.state.text = readStr(draft, 'text');
        if (this.active && this.ports.text() !== this.state.text) this.ports.applyText(this.state.text);
      }
    } finally { this.applying = false; }
    this.persist();
  }

  private drive(): void {
    if (!this.owned() || !this.connection || (this.active && this.ports.paused())) return;
    if (!this.active && this.state.clear === null && this.state.dirty === null && this.state.removals.length === 0) return;
    if (this.service.isUnsupported(this.peerKey)) return;
    if (this.busy) { this.rerun = true; return; }
    this.busy = true;
    const identity = this.connection;
    void this.run(identity).catch((error: Object) => {
      if (this.owned() && identity === this.connection && unsupportedDraftError(error)) {
        this.service.markUnsupported(this.peerKey);
        this.supported = false;
      }
    }).finally((): void => {
      this.busy = false;
      if (this.rerun) { this.rerun = false; this.drive(); }
      if (!this.busy) this.service.settled(this);
    });
  }

  private owned(): boolean { return this.current() && this.service.owns(this); }

  private canApply(identity: string): boolean {
    return this.owned() && identity === this.connection && (!this.active || !this.ports.paused());
  }

  private async run(identity: string): Promise<void> {
    await this.loaded;
    if (!this.canApply(identity)) return;
    if (this.needsRead && !this.supported) {
      this.needsRead = false;
      const before = this.contentEpoch;
      const result = recordOrEmpty(await this.service.invoke(this.device, DRAFT_GET, [this.session]));
      if (!this.owned() || identity !== this.connection || result['sessionKey'] !== this.session || draftRevision(result) < 0) return;
      if (result['draft'] !== undefined && result['draft'] !== null
        && readObj(result, 'draft')['sessionKey'] !== this.session) return;
      this.supported = true;
      if (before === this.contentEpoch && this.state.clear === null) {
        const deferResult = this.active && (this.ports.paused() || this.ports.composing());
        if (result['draft'] !== null && result['draft'] !== undefined) {
          if (deferResult) this.defer(result, 'hydrate');
          else this.apply(result, 'hydrate');
        } else if (result['clearedAt'] !== undefined && (this.state.revision > 0 || this.state.dirty !== null)) {
          if (deferResult) this.defer(result, 'clear');
          else this.apply(result, 'clear');
        } else this.state.revision = Math.max(this.state.revision, draftRevision(result));
      }
      if (this.active) this.changedAttachments(this.latestAttachments);
    }
    if (!this.supported || !this.canApply(identity)) return;
    const clear = this.state.clear;
    if (clear !== null) {
      this.clearing = true;
      try {
        const opts: Record<string, Object> = { 'reason': clear.reason };
        const result = await this.mutate('clear', opts, clear.updatedAt, clear.revision);
        if (!this.canApply(identity) || draftRevision(result) < 0 || this.state.clear !== clear) return;
        this.state.clear = null;
        this.state.revision = Math.max(this.state.revision, draftRevision(result));
        if (result['applied'] === true || clear.reason === 'sent') {
          this.state.clearRevision = draftRevision(result);
          if (this.state.dirty !== null) this.state.dirty.revision = this.state.revision;
        } else if (result['draft'] !== null && result['draft'] !== undefined && this.state.dirty === null) {
          this.apply(result, 'hydrate');
        }
        this.persist(true);
      } finally { this.clearing = false; }
    }
    const epoch = this.contentEpoch;
    for (const id of this.state.removals.slice()) {
      const opts: Record<string, Object> = { 'attachmentId': id };
      const result = await this.mutate('removeAttachment', opts, Date.now(), this.state.revision);
      if (!this.canApply(identity) || epoch !== this.contentEpoch || draftRevision(result) < 0) return;
      this.state.removals = this.state.removals.filter((item: string): boolean => item !== id);
      this.apply(result, 'removeAttachment');
      this.persist(true);
    }
    const dirty = this.state.dirty;
    if (dirty !== null && this.textReady && (!this.active || !this.ports.composing())) {
      this.textReady = false;
      const opts: Record<string, Object> = { 'text': dirty.text };
      const result = await this.mutate('setText', opts, dirty.updatedAt, dirty.revision);
      if (!this.canApply(identity) || epoch !== this.contentEpoch || draftRevision(result) < 0) return;
      if (this.state.dirty === dirty) {
        this.state.dirty = null;
        if (result['applied'] === true) this.state.text = dirty.text;
        else if (this.active && this.ports.composing()) this.defer(result, 'setText');
        else this.apply(result, result['clearedAt'] !== undefined && !result['draft'] ? 'clear' : 'setText');
      } else if (this.state.dirty !== null && (result['applied'] === true || result['clearedAt'] !== undefined)) {
        this.state.dirty.revision = Math.max(this.state.dirty.revision, draftRevision(result));
      }
      this.state.revision = Math.max(this.state.revision, draftRevision(result));
      this.persist();
    }
    for (const entry of this.additions) {
      const id = entry[0];
      const attachment = entry[1];
      this.additions.delete(id);
      if (!this.active || this.state.attachments.some((item: DraftAttachment): boolean => item.id === id)
        || !this.latestAttachments.some((item: DraftAttachment): boolean => item.id === id)) continue;
      const input: Record<string, Object> = {
        'id': id, 'name': attachment.name, 'category': attachment.category, 'size': attachment.size,
        'mimeType': attachment.mimeType, 'ext': attachment.ext, 'remoteRef': attachment.remoteRef,
        'originalName': attachment.originalName,
      };
      const opts: Record<string, Object> = { 'attachment': input };
      this.inFlightAdd = id;
      try {
        const result = await this.mutate('addAttachment', opts, Date.now(), this.state.revision);
        if (!this.canApply(identity) || epoch !== this.contentEpoch || draftRevision(result) < 0) return;
        this.apply(result, 'addAttachment');
      } finally { this.inFlightAdd = ''; }
    }
  }

  private async mutate(op: string, options: Record<string, Object>, updatedAt: number,
    revision: number): Promise<Record<string, Object>> {
    options['op'] = op;
    options['sessionKey'] = this.session;
    options['updatedAt'] = updatedAt;
    if (revision > 0) options['baseRevision'] = revision;
    return recordOrEmpty(await this.service.invoke(this.device, DRAFT_MUTATE, [options]));
  }
}
